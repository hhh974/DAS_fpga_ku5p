`timescale 1ns / 1ps
/*******************************FMC_DAQ500M*******************************
* File Name : clk_freq_meter.v
* Description:
*   片上频率比计：测量 clk_tgt 相对 clk_ref 的频率比。
*
*   用途：判断 LMK04828 输出的 glblclk（250 MHz 域）是否准确。
*   clk_ref 用 MIG 的 ui_clk（来自板上独立 100 MHz 晶振，可信），
*   clk_tgt 接 glblclk（LMK 输出，待测）。
*
*   原理：clk_tgt 域 32bit 自由计数 → 格雷码同步进 clk_ref 域 →
*   每 2^24 个 clk_ref（~50 ms @333 MHz）锁存一次差值。
*   ratio_q = delta >> 8 ≈ (f_tgt / f_ref) × 2^16。
*     f_tgt = 250.000 MHz、f_ref = 333.25 MHz 时 ratio_q ≈ 49163；
*     f_tgt 偏 +0.27% 时 ratio_q ≈ 49293（相差 ~130 个码，清晰可辨）。
*   分辨率约 15 ppm，更新周期 ~50 ms。
*************************************************************************/
module clk_freq_meter (
    input  wire        clk_ref,     // 参考时钟（可信）
    input  wire        clk_tgt,     // 待测时钟
    input  wire        rstn_ref,    // clk_ref 域低有效复位
    output reg  [15:0] ratio_q      // (f_tgt/f_ref)*2^16
);

    //---------------- clk_tgt 域：自由计数 + 格雷码 ----------------
    reg  [31:0] cnt_t  = 32'd0;
    reg  [31:0] gray_t = 32'd0;
    always @(posedge clk_tgt) begin
        cnt_t <= cnt_t + 32'd1;
        // 先在源域寄存 Gray 码，消除二进制计数器翻转时的组合毛刺。
        // Gray 观测滞后一拍，但相邻测量窗口的计数差和更新周期保持不变。
        gray_t <= (cnt_t >> 1) ^ cnt_t;
    end

    //---------------- 同步进 clk_ref 域（格雷码每次只翻 1bit）----------------
    // 保留三级同步；禁止综合为 SRL，确保每一级均为实际触发器。
    (* ASYNC_REG = "TRUE", SHREG_EXTRACT = "NO" *) reg [31:0] g1 = 32'd0;
    (* ASYNC_REG = "TRUE", SHREG_EXTRACT = "NO" *) reg [31:0] g2 = 32'd0;
    (* ASYNC_REG = "TRUE", SHREG_EXTRACT = "NO" *) reg [31:0] g3 = 32'd0;
    always @(posedge clk_ref) begin
        g1 <= gray_t;
        g2 <= g1;
        g3 <= g2;
    end

    // 格雷码 → 二进制（组合逻辑）
    function [31:0] g2b;
        input [31:0] g;
        integer i;
        reg [31:0] b;
        begin
            b[31] = g[31];
            for (i = 30; i >= 0; i = i - 1)
                b[i] = b[i+1] ^ g[i];
            g2b = b;
        end
    endfunction

    wire [31:0] bin_now = g2b(g3);

    //---------------- 每 2^24 个 clk_ref 锁存一次差值 ----------------
    reg  [23:0] ref_cnt  = 24'd0;
    reg  [31:0] bin_prev = 32'd0;

    always @(posedge clk_ref or negedge rstn_ref) begin
        if (!rstn_ref) begin
            ref_cnt  <= 24'd0;
            bin_prev <= 32'd0;
            ratio_q  <= 16'd0;
        end
        else begin
            ref_cnt <= ref_cnt + 24'd1;
            if (ref_cnt == 24'hFF_FFFF) begin
                // 一个周期内 tgt 最多 2^25 个沿，差值 < 2^24，>>8 后稳落 16bit
                ratio_q  <= (bin_now - bin_prev) >> 8;
                bin_prev <= bin_now;
            end
        end
    end

endmodule
