`timescale 1ns / 1ps

// ADC 域定时采集：4 对幅相点组成一个 256 bit 数据拍，经异步 FIFO 交给 DDR4 写端。
// enable 是 ADC 域的电平信号。运行中在周期边界采样它，停采后写端继续处理 FIFO。
// 遇到缺拍、FIFO 满或写超时，停止产生新数据。恢复前需统一复位采集链与 FDMA。
module polar_capture_writer #(
    parameter integer PERIOD_CLK    = 50000,
    parameter integer WIN_CLK       = 25600,
    parameter integer N_FRAMES      = 1024,
    parameter [31:0]  FRAME_BASE    = 32'h0100_0000,
    parameter integer STALL_CYCLES  = 333250,
    parameter integer RUNTIME_CONFIG = 0,
    parameter integer SLOT_BYTES = ((WIN_CLK + 3) / 4) * 32
) (
    // ADC 时钟域
    input  wire         clk_adc,
    input  wire         rstn_adc,
    input  wire         enable,
    // 配置必须在停采并排空后分别在两域提交，均完成后才拉高 enable。
    input  wire         cfg_apply_adc,
    input  wire [31:0]  cfg_window_cycles_adc,
    input  wire [31:0]  cfg_period_cycles_adc,
    input  wire         valid,
    input  wire [15:0]  mag0,
    input  wire [15:0]  ph0,
    input  wire [15:0]  mag1,
    input  wire [15:0]  ph1,

    // DDR4 / FDMA 时钟域
    input  wire         ui_clk,
    input  wire         ui_rstn,
    input  wire         cfg_apply_ui,
    input  wire [15:0]  cfg_frame_beats_ui,
    output wire [31:0]  fdma_waddr,
    output wire         fdma_wareq,
    output wire [15:0]  fdma_wsize,
    input  wire         fdma_wbusy,
    output wire [255:0] fdma_wdata,
    output wire         fdma_wvalid,
    input  wire         fdma_wready,

    // 状态输出均位于 ui_clk 域
    output wire [31:0]  st_frame_wr_cnt,
    output wire         st_fifo_overflow,
    output wire         st_sample_gap,
    output wire         st_capture_active,  // 采集调度运行中，包含帧间空档
    output wire         st_write_timeout,
    output wire         st_idle,            // 源端、FIFO 和 FDMA 连续四拍确认空闲
    output wire [1:0]   st_writer_state
);
    localparam integer PAIRS_PER_BEAT = 4;
    localparam [1:0] LAST_PAIR_INDEX = PAIRS_PER_BEAT - 1;
    localparam integer FRAME_BEATS = (WIN_CLK + PAIRS_PER_BEAT - 1) / PAIRS_PER_BEAT;
    localparam integer PERIOD_COUNTER_WIDTH = RUNTIME_CONFIG ? 32 : ((PERIOD_CLK < 4) ? 2 : $clog2(PERIOD_CLK));

    wire         fifo_full;
    wire         fifo_empty;
    wire         fifo_wr_rst_busy;
    wire         fifo_rd_rst_busy;
    wire [255:0] fifo_read_data;
    wire         fifo_read_en;

    reg [PERIOD_COUNTER_WIDTH-1:0] cycle_in_period_adc;
    reg         capture_running_adc;
    reg         fifo_overflow_adc;
    reg         sample_gap_adc;
    reg [191:0] pack_shift_adc;
    reg [255:0] packed_beat_adc;
    reg         packed_beat_pending_adc;

    reg [31:0] active_window_cycles_adc;
    reg [31:0] active_period_cycles_adc;
    wire cfg_commit_adc = RUNTIME_CONFIG && cfg_apply_adc && !capture_running_adc &&
                          !packed_beat_pending_adc && !enable &&
                          (cfg_window_cycles_adc != 0) &&
                          (cfg_period_cycles_adc >= cfg_window_cycles_adc) &&
                          (((cfg_window_cycles_adc - 1) >> 2) < SLOT_BYTES / 32);

    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            active_window_cycles_adc <= WIN_CLK;
            active_period_cycles_adc <= PERIOD_CLK;
        end else if (cfg_commit_adc) begin
            active_window_cycles_adc <= cfg_window_cycles_adc;
            active_period_cycles_adc <= cfg_period_cycles_adc;
        end
    end

    // 两域配置由上层握手原子提交；本模块的状态量仅跨单比特。
    // 幅相数据通过下方的异步 FIFO 跨域。
    reg fifo_read_ready_ui;
    reg source_busy_adc;
    (* ASYNC_REG = "TRUE" *) reg [1:0] source_busy_ui_sync;
    reg [3:0] idle_confirm_ui;
    (* ASYNC_REG = "TRUE" *) reg [1:0] fifo_read_ready_adc_sync;
    (* ASYNC_REG = "TRUE" *) reg [1:0] write_timeout_adc_sync;
    (* ASYNC_REG = "TRUE" *) reg [1:0] fifo_overflow_ui_sync;
    (* ASYNC_REG = "TRUE" *) reg [1:0] sample_gap_ui_sync;
    (* ASYNC_REG = "TRUE" *) reg [1:0] capture_running_ui_sync;

    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            fifo_read_ready_adc_sync <= 2'b00;
            write_timeout_adc_sync   <= 2'b00;
            source_busy_adc          <= 1'b1;
        end else begin
            fifo_read_ready_adc_sync <= {fifo_read_ready_adc_sync[0], fifo_read_ready_ui};
            write_timeout_adc_sync   <= {write_timeout_adc_sync[0], st_write_timeout};
            source_busy_adc <= enable || capture_running_adc ||
                               packed_beat_pending_adc || fifo_wr_rst_busy;
        end
    end

    always @(posedge ui_clk) begin
        if (!ui_rstn) begin
            fifo_read_ready_ui       <= 1'b0;
            fifo_overflow_ui_sync    <= 2'b00;
            sample_gap_ui_sync       <= 2'b00;
            capture_running_ui_sync <= 2'b00;
            source_busy_ui_sync     <= 2'b11;
        end else begin
            fifo_read_ready_ui       <= !fifo_rd_rst_busy;
            fifo_overflow_ui_sync    <= {fifo_overflow_ui_sync[0], fifo_overflow_adc};
            sample_gap_ui_sync       <= {sample_gap_ui_sync[0], sample_gap_adc};
            capture_running_ui_sync <= {capture_running_ui_sync[0], capture_running_adc};
            source_busy_ui_sync <= {source_busy_ui_sync[0], source_busy_adc};
        end
    end

    assign st_fifo_overflow   = fifo_overflow_ui_sync[1];
    assign st_sample_gap      = sample_gap_ui_sync[1];
    assign st_capture_active  = capture_running_ui_sync[1];

    // 源端包含最后一个待入队拍；再留四个 UI 周期覆盖 FIFO 指针可见延迟。
    wire idle_now_ui = !source_busy_ui_sync[1] && !capture_running_ui_sync[1] &&
                       fifo_empty && !fifo_rd_rst_busy &&
                       (st_writer_state == 2'd0) && !fdma_wbusy;
    always @(posedge ui_clk) begin
        if (!ui_rstn || !idle_now_ui || (RUNTIME_CONFIG && cfg_apply_ui))
            idle_confirm_ui <= 4'b0000;
        else
            idle_confirm_ui <= {idle_confirm_ui[2:0], 1'b1};
    end
    assign st_idle = (&idle_confirm_ui) && idle_now_ui;

    // ADC 域窗口控制。正常停采等周期结束，故障则立刻停止后续采样。
    wire capture_fault_adc     = fifo_overflow_adc || sample_gap_adc || write_timeout_adc_sync[1];
    wire capture_allowed_adc   = fifo_read_ready_adc_sync[1] && !fifo_wr_rst_busy && !capture_fault_adc;
    wire capture_window_adc    = capture_running_adc && (cycle_in_period_adc < active_window_cycles_adc);
    wire period_end_adc        = cycle_in_period_adc == active_period_cycles_adc - 1;
    wire sample_gap_now_adc    = capture_window_adc && !valid;
    wire fifo_overflow_now_adc = packed_beat_pending_adc && fifo_full;

    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            capture_running_adc <= 1'b0;
            cycle_in_period_adc <= 0;
        end else if (!capture_allowed_adc || sample_gap_now_adc || fifo_overflow_now_adc) begin
            capture_running_adc <= 1'b0;
            cycle_in_period_adc <= 0;
        end else if (!capture_running_adc || period_end_adc) begin
            capture_running_adc <= enable && valid;
            cycle_in_period_adc <= 0;
        end else begin
            cycle_in_period_adc <= cycle_in_period_adc + 1'b1;
        end
    end

    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            sample_gap_adc    <= 1'b0;
            fifo_overflow_adc <= 1'b0;
        end else if (capture_allowed_adc) begin
            if (sample_gap_now_adc)
                sample_gap_adc <= 1'b1;
            if (fifo_overflow_now_adc)
                fifo_overflow_adc <= 1'b1;
        end
    end

    // 打包与入队相差一拍。最早的样点在 [31:0]，低 16 位幅度，高 16 位相位。
    wire [63:0] sample_pair_adc = {ph1, mag1, ph0, mag0};
    wire take_sample_pair_adc = capture_window_adc && valid && capture_allowed_adc;
    wire last_window_pair_adc = cycle_in_period_adc == active_window_cycles_adc - 1;
    wire pack_beat_now_adc = take_sample_pair_adc &&
                            ((cycle_in_period_adc[1:0] == LAST_PAIR_INDEX) || last_window_pair_adc);
    // 窗口结束或下一对样点无效时，仍可把前一拍已完成的 256 bit 数据送入 FIFO。
    wire fifo_write_en = packed_beat_pending_adc && !fifo_full && capture_allowed_adc;

    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            pack_shift_adc          <= 192'd0;
            packed_beat_adc         <= 256'd0;
            packed_beat_pending_adc <= 1'b0;
        end else begin
            packed_beat_pending_adc <= pack_beat_now_adc && !fifo_overflow_now_adc;

            if (take_sample_pair_adc)
                pack_shift_adc <= {sample_pair_adc, pack_shift_adc[191:64]};
            if (pack_beat_now_adc) begin
                // 窗口末拍不足四对时按有效对数保留低位，高位补零。
                // 例如奇数微秒含 250 mod 4 = 2 对尾拍，绝不吞掉真实样点。
                case (cycle_in_period_adc[1:0])
                    2'd0: packed_beat_adc <= {192'd0, sample_pair_adc};
                    2'd1: packed_beat_adc <= {128'd0, sample_pair_adc, pack_shift_adc[191:128]};
                    2'd2: packed_beat_adc <= {64'd0, sample_pair_adc, pack_shift_adc[191:64]};
                    default: packed_beat_adc <= {sample_pair_adc, pack_shift_adc};
                endcase
            end
        end
    end

    fifo_256x512 u_fifo (
        .rst         (!rstn_adc),
        .wr_clk      (clk_adc),
        .wr_en       (fifo_write_en),
        .din         (packed_beat_adc),
        .full        (fifo_full),
        .wr_rst_busy (fifo_wr_rst_busy),
        .rd_clk      (ui_clk),
        .rd_en       (fifo_read_en),
        .dout        (fifo_read_data),
        .empty       (fifo_empty),
        .rd_rst_busy (fifo_rd_rst_busy)
    );

    // 写端的启动依据是 FIFO 有数据。源端停采时，等待中的整帧照常写完。
    fdma_frame_wr #(
        .N_FRAMES     (N_FRAMES),
        .FRAME_BASE   (FRAME_BASE),
        .FRAME_BEATS  (FRAME_BEATS),
        .STALL_CYCLES (STALL_CYCLES),
        .RUNTIME_CONFIG (RUNTIME_CONFIG),
        .SLOT_BYTES (SLOT_BYTES)
    ) u_writer (
        .clk           (ui_clk),
        .rstn          (ui_rstn),
        .cfg_apply     (cfg_apply_ui),
        .cfg_frame_beats (cfg_frame_beats_ui),
        .source_fault  (st_fifo_overflow || st_sample_gap),
        .fifo_dout     (fifo_read_data),
        .fifo_empty    (fifo_empty || fifo_rd_rst_busy),
        .fifo_rd_en    (fifo_read_en),
        .frame_wr_cnt  (st_frame_wr_cnt),
        .write_timeout (st_write_timeout),
        .state_debug   (st_writer_state),
        .fdma_waddr    (fdma_waddr),
        .fdma_wareq    (fdma_wareq),
        .fdma_wsize    (fdma_wsize),
        .fdma_wbusy    (fdma_wbusy),
        .fdma_wdata    (fdma_wdata),
        .fdma_wvalid   (fdma_wvalid),
        .fdma_wready   (fdma_wready)
    );

    // synthesis translate_off
    initial begin
        if (WIN_CLK < 1 || PERIOD_CLK < WIN_CLK ||
            (!RUNTIME_CONFIG && (WIN_CLK % PAIRS_PER_BEAT != 0 || PERIOD_CLK == WIN_CLK)))
            $fatal(1, "Invalid default capture window or period");
    end
    // synthesis translate_on
endmodule
