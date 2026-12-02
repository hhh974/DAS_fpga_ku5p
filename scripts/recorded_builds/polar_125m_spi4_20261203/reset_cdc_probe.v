`timescale 1ns / 1ps
// 仅用于独立结构检查；FIFO 由实际厂商 DCP 链接，不使用行为 FIFO。
module reset_cdc_probe #(
    parameter REGISTERED = 0
) (
    input clk_adc, input ui_clk, input base_pin_rstn, input clear_command,
    input wr_en, input rd_en, input [255:0] din,
    output [255:0] dout, output full, output empty,
    output wr_rst_busy, output rd_rst_busy
);
    (* ASYNC_REG = "TRUE" *) reg [2:0] base_sync = 0;
    (* ASYNC_REG = "TRUE" *) reg [3:0] clear_sync = 0;
    always @(posedge clk_adc or negedge base_pin_rstn)
        if (!base_pin_rstn) base_sync <= 0;
        else base_sync <= {base_sync[1:0], 1'b1};
    always @(posedge clk_adc)
        clear_sync <= {clear_sync[2:0], clear_command};
    wire capture_rstn_adc;
    generate
        if (REGISTERED) begin : registered_reset
            capture_adc_reset u_reset (
                .clk_adc(clk_adc), .base_rstn_adc(base_sync[2]),
                .clear_adc(clear_sync[3]), .capture_rstn_adc(capture_rstn_adc)
            );
        end else begin : combined_reset
            assign capture_rstn_adc = base_sync[2] && !clear_sync[3];
        end
    endgenerate
    (* DONT_TOUCH = "TRUE" *) fifo_256x512 u_fifo (
        .rst(!capture_rstn_adc), .wr_clk(clk_adc), .rd_clk(ui_clk),
        .wr_en(wr_en), .rd_en(rd_en), .din(din), .dout(dout),
        .full(full), .empty(empty), .wr_rst_busy(wr_rst_busy), .rd_rst_busy(rd_rst_busy)
    );
endmodule
