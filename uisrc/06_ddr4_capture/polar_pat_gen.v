`timescale 1ns / 1ps
/*******************************FMC_DAQ500M*******************************
* File Name : polar_pat_gen.v
* Description:
*   上板自检用的"假极性数据发生器"（替代 ADC 的 CORDIC 输出）。
*
*   每个采集窗口从 0 开始重新计数，窗口内每拍产生 2 个点：
*     mag0 = idx, mag1 = idx+1, ph0 = ~idx, ph1 = ~(idx+1), idx += 2
*   所以每一帧的数据都是固定的：
*     第 b 拍第 i 个点 = { ~(b*8+i)[15:0], (b*8+i)[15:0] }
*
*   配合 frame_wr_verify 的 CHECK_SRC=2（图案比对）就能在片内直接判断
*   "打包顺序 / 帧边界 / DDR4 写读"全链路是否正确，而且不占 BRAM。
*
*   注意：它只是把数据源替换掉，采集窗口、打包、跨时钟、帧寻址全部走真实路径。
*************************************************************************/
module polar_pat_gen (
    input  wire        clk,
    input  wire        rstn,
    input  wire        win_en,          // 采集窗口指示（来自 polar_capture）

    output wire [15:0] mag0,
    output wire [15:0] ph0,
    output wire [15:0] mag1,
    output wire [15:0] ph1,
    output wire        valid
);

    reg [15:0] idx;

    // 窗口外清零：保证每一帧都从 idx=0 开始，图案固定可预测
    always @(posedge clk) begin
        if (!rstn)
            idx <= 16'd0;
        else if (win_en)
            idx <= idx + 16'd2;
        else
            idx <= 16'd0;
    end

    assign mag0  = idx;
    assign mag1  = idx + 16'd1;
    assign ph0   = ~idx;
    assign ph1   = ~(idx + 16'd1);
    assign valid = 1'b1;

endmodule
