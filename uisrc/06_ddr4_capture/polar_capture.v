`timescale 1ns / 1ps
/*******************************FMC_DAQ500M*******************************
* File Name : polar_capture.v
* Description:
*   幅度/相位（极坐标）数据的"定时窗口采集 + 打包"模块，工作在 250 MHz 域。
*
*   工作方式:
*     - 每 PERIOD_CLK 个时钟为一个周期（默认 50000 = 200 us @250MHz）；
*     - 周期内前 WIN_CLK 个时钟开启采集窗（默认 25600 = 102.4 us @250MHz）；
*     - 窗口内每拍收 2 个点（sample0/sample1），每 8 个点打包成 1 拍 256 bit；
*     - 每帧固定 FRAME_BEATS = 2*WIN_CLK/8 拍（默认 6400 拍 = 204800 B = 200 KiB）。
*
*   数据格式（每点 32 bit）:
*     [31:16] = phase  (CORDIC 输出原样)
*     [15: 0] = magnitude
*     一拍 256 bit 内: sample0 在 [31:0]，sample1 在 [63:32] …… sample7 在 [255:224]
*     即时间顺序从低字节到高字节（小端、先采先放）。
*
*   错误处理:
*     - 若窗口结束时没凑满 FRAME_BEATS 拍（DSP 掉点 / 溢出），
*       先补齐当前半拍（后面补零），再补零拍直到凑满 FRAME_BEATS，
*       同时 err_short +1，保证"每帧拍数恒定"，下游环形缓冲不会错位。
*************************************************************************/
module polar_capture #(
    parameter integer PERIOD_CLK = 50000,       // 200 us @ 250 MHz
    parameter integer WIN_CLK    = 25600        // 102.4 us @ 250 MHz
)(
    input  wire         clk,
    input  wire         rstn,
    input  wire         enable,

    // 极坐标输入（每拍 2 个点）
    input  wire [15:0]  mag0,
    input  wire [15:0]  ph0,
    input  wire [15:0]  mag1,
    input  wire [15:0]  ph1,
    input  wire         valid,          // = cha_polar_valid

    // 打包输出（每拍 8 个点）
    output reg  [255:0] beat,
    output reg          beat_valid,

    // 状态
    output wire         win_en,
    output wire [15:0]  sample_cnt,     // 本窗口已收点数
    output reg  [31:0]  err_short,      // 短帧次数
    output reg  [31:0]  frame_done_cnt  // 已产生帧数
);

    localparam integer FRAME_SAMPLES = 2 * WIN_CLK;
    localparam integer FRAME_BEATS   = FRAME_SAMPLES / 8;

    // 综合期检查（不满足的话整帧就不对齐了）
    // synopsys translate_off
    initial begin
        if ((WIN_CLK % 4) != 0)
            $error("WIN_CLK must be a multiple of 4");
        if (PERIOD_CLK <= WIN_CLK)
            $error("PERIOD_CLK must be greater than WIN_CLK");
    end
    // synopsys translate_on

    reg  [31:0] per_cnt;
    wire [31:0] per_cnt_nxt = (per_cnt == (PERIOD_CLK - 1)) ? 32'd0 : (per_cnt + 32'd1);

    // enable 只在"周期结束那一拍"生效，保证：
    //   1) 上电 enable 由 0 变 1 时，第一帧从窗口起点开始，不会半帧；
    //   2) 运行中拉低 enable 也不会把正在采的这一帧截断（避免写状态机卡死）。
    reg run;
    always @(posedge clk) begin
        if (!rstn)
            run <= 1'b0;
        else if (per_cnt == (PERIOD_CLK - 1))
            run <= enable;
    end

    assign win_en = run && (per_cnt < WIN_CLK);

    reg  [255:0] sh;            // 移位寄存器：已收的 0~3 个 64bit 点对
    reg  [1:0]   pcnt;          // 当前拍里已收的点对数
    reg  [15:0]  beat_idx;      // 本帧已产生拍数
    reg  [15:0]  sidx;          // 本窗口已收点数
    reg          pad;           // 补零状态
    reg          win_en_d;

    assign sample_cnt = sidx;

    // 本拍是否产生一拍 256bit
    wire beat_fire = win_en && valid && (!pad) && (pcnt == 2'd3) && (beat_idx < FRAME_BEATS);
    wire last_beat = beat_fire && (beat_idx == (FRAME_BEATS - 1));
    wire win_fall  = win_en_d && (!win_en);

    // 补零时"这一拍是不是最后一拍"
    wire pad_last  = pad && (beat_idx == (FRAME_BEATS - 1));

    always @(posedge clk) begin
        if (!rstn) begin
            per_cnt        <= 32'd0;
            win_en_d       <= 1'b0;
            beat           <= 256'd0;
            beat_valid     <= 1'b0;
            sh             <= 256'd0;
            pcnt           <= 2'd0;
            beat_idx       <= 16'd0;
            sidx           <= 16'd0;
            pad            <= 1'b0;
            err_short      <= 32'd0;
            frame_done_cnt <= 32'd0;
        end
        else begin
            per_cnt  <= per_cnt_nxt;
            win_en_d <= win_en;
            beat_valid <= 1'b0;

            // ---- 新周期开始前一拍：清帧内计数 ----
            // 注意必须放在窗口开始"之前"（per_cnt == PERIOD_CLK-1），
            // 否则会和同一拍的采集赋值冲突（同一 always 块后写的赢）。
            if (per_cnt == (PERIOD_CLK - 1)) begin
                beat_idx <= 16'd0;
                sidx     <= 16'd0;
                pcnt     <= 2'd0;
                sh       <= 256'd0;
                pad      <= 1'b0;
            end

            // ---- 正常采集 ----
            // 注意是"右移"：最早的点要落在 beat 的最低 32 bit，方便主机按小端顺序读。
            if (win_en && valid && !pad && (beat_idx < FRAME_BEATS)) begin
                sh   <= {ph1, mag1, ph0, mag0, sh[255:64]};
                sidx <= sidx + 16'd2;
                if (pcnt == 2'd3) begin
                    beat       <= {ph1, mag1, ph0, mag0, sh[255:64]};
                    beat_valid <= 1'b1;
                    pcnt       <= 2'd0;
                    beat_idx   <= beat_idx + 16'd1;
                end
                else begin
                    pcnt <= pcnt + 2'd1;
                end
            end

            if (last_beat)
                frame_done_cnt <= frame_done_cnt + 32'd1;

            // ---- 窗口结束但帧没凑满：进入补零 ----
            if (win_fall && (beat_idx != FRAME_BEATS) && (!pad)) begin
                pad       <= 1'b1;
                err_short <= err_short + 32'd1;
            end

            // ---- 补零：一拍一个时钟，很快补齐 ----
            if (pad) begin
                if (beat_idx >= FRAME_BEATS) begin
                    pad <= 1'b0;
                end
                else if (pcnt != 2'd0) begin
                    // 半拍：把已有的 pcnt 个点对挪到低位，高位补零
                    case (pcnt)
                        2'd1:    beat <= {192'd0, sh[255:192]};
                        2'd2:    beat <= {128'd0, sh[255:128]};
                        2'd3:    beat <= {64'd0,  sh[255:64]};
                        default: beat <= 256'd0;
                    endcase
                    beat_valid <= 1'b1;
                    pcnt       <= 2'd0;
                    beat_idx   <= beat_idx + 16'd1;
                end
                else begin
                    beat       <= 256'd0;
                    beat_valid <= 1'b1;
                    beat_idx   <= beat_idx + 16'd1;
                end

                if (pad_last)
                    frame_done_cnt <= frame_done_cnt + 32'd1;
            end
        end
    end

endmodule
