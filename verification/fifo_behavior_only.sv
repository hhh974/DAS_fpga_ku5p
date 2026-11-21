`timescale 1ns/1ps

// 512-entry behavioral FWFT FIFO. The common module name replaces the generated
// FIFO model in this test only. Gray pointers model visibility latency.
module fifo_256x512 (
    input  wire         rst,
    input  wire         wr_clk,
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
    reg [255:0] mem [0:511];
    reg [9:0] wr_ptr, rd_ptr;
    reg [9:0] wr_gray, rd_gray;
    reg [9:0] wr_gray_meta, wr_gray_rd, rd_gray_meta, rd_gray_wr;
    reg [1:0] wr_reset, rd_reset;
    wire [9:0] next_wr = wr_ptr + 10'd1;
    wire [9:0] next_rd = rd_ptr + 10'd1;

    assign full = wr_gray == {~rd_gray_wr[9:8], rd_gray_wr[7:0]};
    assign empty = rd_gray == wr_gray_rd;
    assign dout = mem[rd_ptr[8:0]];
    assign wr_rst_busy = |wr_reset;
    assign rd_rst_busy = |rd_reset;

    always @(posedge wr_clk) begin
        if (rst) begin
            wr_ptr <= 0;
            wr_gray <= 0;
            rd_gray_meta <= 0;
            rd_gray_wr <= 0;
            wr_reset <= 2'b11;
        end else begin
            wr_reset <= {wr_reset[0], 1'b0};
            rd_gray_meta <= rd_gray;
            rd_gray_wr <= rd_gray_meta;
            if (wr_en) begin
                if (full || wr_rst_busy)
                    $fatal(1, "Write issued while behavioral FIFO is unavailable");
                mem[wr_ptr[8:0]] <= din;
                wr_ptr <= next_wr;
                wr_gray <= next_wr ^ (next_wr >> 1);
            end
        end
    end

    always @(posedge rd_clk) begin
        if (rst) begin
            rd_ptr <= 0;
            rd_gray <= 0;
            wr_gray_meta <= 0;
            wr_gray_rd <= 0;
            rd_reset <= 2'b11;
        end else begin
            rd_reset <= {rd_reset[0], 1'b0};
            wr_gray_meta <= wr_gray;
            wr_gray_rd <= wr_gray_meta;
            if (rd_en) begin
                if (empty || rd_rst_busy)
                    $fatal(1, "Read issued while behavioral FIFO is unavailable");
                rd_ptr <= next_rd;
                rd_gray <= next_rd ^ (next_rd >> 1);
            end
        end
    end
endmodule



