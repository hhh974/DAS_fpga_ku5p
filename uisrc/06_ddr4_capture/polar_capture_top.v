`timescale 1ns / 1ps
/*******************************FMC_DAQ500M*******************************
* File Name : polar_capture_top.v
* Description:
*   极坐标（幅度/相位）定时窗口采集 -> 打包 -> 异步 FIFO -> ui_FDMA -> DDR4，
*   并且每帧写完立刻读回比对（frame_wr_verify），片内直接给出"对不对"。
*
*   连线示意:
*
*   [250 MHz / glblclk]
*     cha_magnitude0/1, cha_phase0/1, cha_polar_valid
*            │
*            ▼
*     polar_capture ──256bit/拍──► fifo_256x512 ──► frame_wr_verify ──► ui_FDMA
*                                                       │        │        ├─ 写
*                                                       │        │        └─ 读回
*                                                       │        └──► 影子 BRAM
*                                                       └──► chk_ok / chk_bad / first_err_*
*
*   默认参数（500 MSPS、200 µs 周期、102.4 µs 窗口、一帧 200 KiB）:
*     PERIOD_CLK = 50000, WIN_CLK = 25600
*     FRAME_SAMPLES = 51200 点, FRAME_BEATS = 6400 拍, FRAME_BYTES = 204800
*************************************************************************/
module polar_capture_top #(
    parameter integer PERIOD_CLK = 50000,
    parameter integer WIN_CLK    = 25600,
    parameter integer N_FRAMES   = 1024,            // 环形缓冲帧数，必须是 2 的幂
    parameter [31:0]  FRAME_BASE = 32'h0100_0000,   // 帧数据起始地址
    parameter integer VER_BEATS  = 1024,            // 每帧校验前多少拍（<= 6400）
    parameter integer SRC_PATTERN = 0,              // 1 = 用内部图案发生器（上板自检）
    parameter integer CHECK_SRC   = 1               // 0=不校验 1=影子 2=图案
)(
    //---------------- 250 MHz 数据域 ----------------
    input  wire         clk_adc,        // glblclk 250 MHz
    input  wire         rstn_adc,       // 与 clk_adc 同步的低有效复位
    input  wire         enable,         // 采集使能（准静态）

    input  wire [15:0]  mag0,
    input  wire [15:0]  ph0,
    input  wire [15:0]  mag1,
    input  wire [15:0]  ph1,
    input  wire         valid,          // cha_polar_valid

    //---------------- ui_clk 域 ----------------
    input  wire         ui_clk,         // MIG c0_ddr4_ui_clk 333.25 MHz
    input  wire         ui_rstn,        // proc_sys_reset peripheral_aresetn

    //---------------- ui_FDMA 写侧 ----------------
    output wire [31:0]  fdma_waddr,
    output wire         fdma_wareq,
    output wire [15:0]  fdma_wsize,
    input  wire         fdma_wbusy,
    output wire [255:0] fdma_wdata,
    output wire         fdma_wvalid,
    input  wire         fdma_wready,

    //---------------- ui_FDMA 读侧（校验用）----------------
    output wire [31:0]  fdma_raddr,
    output wire         fdma_rareq,
    output wire [15:0]  fdma_rsize,
    input  wire         fdma_rbusy,
    input  wire [255:0] fdma_rdata,
    input  wire         fdma_rvalid,
    output wire         fdma_rready,

    //---------------- 状态（接 ILA / AXI-Lite / LED）----------------
    output wire [31:0]  st_frame_wr_cnt,    // 已写入 DDR4 的帧数
    output wire [31:0]  st_frame_done_cnt,  // 采集侧产生的帧数
    output wire [31:0]  st_err_short,       // 短帧次数（DSP 掉点）
    output wire [31:0]  st_err_drop,        // FIFO 满丢拍数
    output wire         st_win_en,
    output wire [15:0]  st_sample_cnt,
    output wire [2:0]   st_dbg,             // frame_wr_verify 状态机当前状态（ILA 观测用）

    //---------------- 校验结果 ----------------
    output wire [31:0]  st_chk_ok,          // 校验通过帧数
    output wire [31:0]  st_chk_bad,         // 校验失败帧数
    output wire [31:0]  st_chk_err_beats,   // 累计错拍数
    output wire [15:0]  st_first_err_idx,   // 第一个错拍的帧内序号
    output wire [255:0] st_first_err_exp,   // 期望数据
    output wire [255:0] st_first_err_got,   // 实际读回数据
    output wire [31:0]  st_rd_err_cnt,      // 读回拍数异常帧数
    output wire [31:0]  st_rd_to_cnt        // 读回超时次数
);

    localparam integer FRAME_SAMPLES = 2 * WIN_CLK;
    localparam integer FRAME_BEATS   = FRAME_SAMPLES / 8;
    localparam integer FRAME_BYTES   = FRAME_SAMPLES * 4;

    //------------------------------------------------------------------
    // 250 MHz 域：窗口 + 打包（数据源可选：外部 ADC 或内部图案发生器）
    //------------------------------------------------------------------
    wire [255:0] beat;
    wire         beat_valid;

    // 上板自检用的假极性数据（每帧从 0 重新计数）
    wire [15:0] pat_mag0, pat_ph0, pat_mag1, pat_ph1;
    wire        pat_valid;

    polar_pat_gen u_pat (
        .clk    (clk_adc),
        .rstn   (rstn_adc),
        .win_en (st_win_en),
        .mag0   (pat_mag0),
        .ph0    (pat_ph0),
        .mag1   (pat_mag1),
        .ph1    (pat_ph1),
        .valid  (pat_valid)
    );

    wire [15:0] cap_mag0  = SRC_PATTERN ? pat_mag0 : mag0;
    wire [15:0] cap_ph0   = SRC_PATTERN ? pat_ph0  : ph0;
    wire [15:0] cap_mag1  = SRC_PATTERN ? pat_mag1 : mag1;
    wire [15:0] cap_ph1   = SRC_PATTERN ? pat_ph1  : ph1;
    wire        cap_valid = SRC_PATTERN ? pat_valid : valid;

    polar_capture #(
        .PERIOD_CLK (PERIOD_CLK),
        .WIN_CLK    (WIN_CLK)
    ) u_cap (
        .clk            (clk_adc),
        .rstn           (rstn_adc),
        .enable         (enable),
        .mag0           (cap_mag0),
        .ph0            (cap_ph0),
        .mag1           (cap_mag1),
        .ph1            (cap_ph1),
        .valid          (cap_valid),
        .beat           (beat),
        .beat_valid     (beat_valid),
        .win_en         (st_win_en),
        .sample_cnt     (st_sample_cnt),
        .err_short      (st_err_short),
        .frame_done_cnt (st_frame_done_cnt)
    );

    //------------------------------------------------------------------
    // 异步 FIFO（250 MHz -> 333.25 MHz）
    //------------------------------------------------------------------
    wire         fifo_full;
    wire         fifo_empty;
    wire [255:0] fifo_dout;
    wire         fifo_rd_en;
    wire         fifo_wr_rst_busy, fifo_rd_rst_busy;

    reg  [31:0]  err_drop;

    always @(posedge clk_adc) begin
        if (!rstn_adc)
            err_drop <= 32'd0;
        else if (beat_valid && fifo_full)
            err_drop <= err_drop + 32'd1;
    end

    fifo_256x512 u_fifo (
        .wr_clk      (clk_adc),
        .rst         (~rstn_adc),       // FIFO Generator 的 rst 是高有效、同步于 wr_clk
        .wr_en       (beat_valid && (!fifo_full)),
        .din         (beat),
        .full        (fifo_full),
        .wr_rst_busy (fifo_wr_rst_busy),

        .rd_clk      (ui_clk),
        .rd_en       (fifo_rd_en),
        .dout        (fifo_dout),
        .empty       (fifo_empty),
        .rd_rst_busy (fifo_rd_rst_busy)
    );

    //------------------------------------------------------------------
    // ui_clk 域：写帧 + 读回校验
    //------------------------------------------------------------------
    frame_wr_verify #(
        .AXI_ADDR_W  (32),
        .N_FRAMES    (N_FRAMES),
        .FRAME_BASE  (FRAME_BASE),
        .FRAME_BYTES (FRAME_BYTES),
        .FRAME_BEATS (FRAME_BEATS),
        .VER_BEATS   (VER_BEATS),
        .CHECK_SRC   (CHECK_SRC)
    ) u_wr (
        .clk            (ui_clk),
        .rstn           (ui_rstn),
        .enable         (enable),
        .fifo_dout      (fifo_dout),
        .fifo_empty     (fifo_empty),
        .fifo_rd_en     (fifo_rd_en),
        .frame_wr_cnt   (st_frame_wr_cnt),
        .chk_ok_frames  (st_chk_ok),
        .chk_bad_frames (st_chk_bad),
        .chk_err_beats  (st_chk_err_beats),
        .first_err_idx  (st_first_err_idx),
        .first_err_exp  (st_first_err_exp),
        .first_err_got  (st_first_err_got),
        .rd_err_cnt     (st_rd_err_cnt),
        .rd_to_cnt      (st_rd_to_cnt),
        .busy           (),
        .st_dbg         (st_dbg),

        .fdma_waddr     (fdma_waddr),
        .fdma_wareq     (fdma_wareq),
        .fdma_wsize     (fdma_wsize),
        .fdma_wbusy     (fdma_wbusy),
        .fdma_wdata     (fdma_wdata),
        .fdma_wvalid    (fdma_wvalid),
        .fdma_wready    (fdma_wready),

        .fdma_raddr     (fdma_raddr),
        .fdma_rareq     (fdma_rareq),
        .fdma_rsize     (fdma_rsize),
        .fdma_rbusy     (fdma_rbusy),
        .fdma_rdata     (fdma_rdata),
        .fdma_rvalid    (fdma_rvalid),
        .fdma_rready    (fdma_rready)
    );

    assign st_err_drop = err_drop;

endmodule
