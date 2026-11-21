`timescale 1ns / 1ps
/*******************************FMC_DAQ500M*******************************
* File Name : fifo_256x512.v
* Description:
*   256 bit x 512 深 异步 FIFO 的【仿真模型】，接口与 Xilinx FIFO Generator
*   （Independent Clocks / Block RAM / First-Word Fall-Through）一致。
*
*   ⚠ 本文件只用于仿真，不可综合！
*     综合时请在 Vivado 里生成 fifo_generator：
*       - Interface Type : Native
*       - Fifo Implementation : Independent Clocks Block RAM
*       - Read Mode : First Word Fall Through
*       - Write Width/Depth : 256 / 512
*       - Read  Width/Depth : 256 / 512
*       - 勾选 "Reset Pin"（可选），输入时钟分别接 clk_adc(250M) 和 ui_clk(333.25M)
*     生成后把模块名改成 fifo_256x512（或改本设计的例化名），端口一一对应。
*************************************************************************/
module fifo_256x512 (
    input  wire         wr_clk,
    input  wire         rst,            // 高有效，与 FIFO Generator 的 rst 对应
    input  wire         wr_en,
    input  wire [255:0] din,
    output wire         full,
    output wire         wr_rst_busy,

    input  wire         rd_clk,
    input  wire         rd_en,
    output wire [255:0] dout,
    output wire         empty,
    output wire         rd_rst_busy
);

    localparam integer DEPTH = 512;

    reg [255:0] mem [0:DEPTH-1];
    integer wcnt = 0;
    integer rcnt = 0;

    assign full  = ((wcnt - rcnt) >= DEPTH);
    assign empty = (wcnt == rcnt);
    assign dout  = mem[rcnt % DEPTH];

    assign wr_rst_busy = 1'b0;
    assign rd_rst_busy = 1'b0;

    always @(posedge wr_clk) begin
        if (rst) begin
            wcnt <= 0;
        end
        else if (wr_en && !full) begin
            mem[wcnt % DEPTH] <= din;
            wcnt <= wcnt + 1;
        end
    end

    always @(posedge rd_clk) begin
        if (rst)
            rcnt <= 0;
        else if (rd_en && !empty)
            rcnt <= rcnt + 1;
    end

endmodule
