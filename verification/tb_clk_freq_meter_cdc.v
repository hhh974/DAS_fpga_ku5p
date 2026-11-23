`timescale 1ns / 1ps

// 检查源域 Gray 单比特变化和完整测量窗口的频率结果；跨域结构由综合报告另行检查。
module tb_clk_freq_meter_cdc;
    reg clk_ref = 1'b0;
    reg clk_tgt = 1'b0;
    reg rstn_ref = 1'b0;
    wire [15:0] ratio_q;
    reg [31:0] previous_gray = 32'd0;
    reg [31:0] changed_bits;
    integer measured_edges = 0;

    always #5 clk_ref = ~clk_ref;
    always #10 clk_tgt = ~clk_tgt;
    clk_freq_meter dut (.clk_ref(clk_ref), .clk_tgt(clk_tgt), .rstn_ref(rstn_ref), .ratio_q(ratio_q));

    always @(negedge clk_tgt) begin
        changed_bits = dut.gray_t ^ previous_gray;
        if ((changed_bits & (changed_bits - 32'd1)) != 0)
            $fatal(1, "Source Gray code changed more than one bit");
        previous_gray = dut.gray_t;
        measured_edges = measured_edges + 1;
    end

    initial begin
        repeat (8) @(negedge clk_ref);
        rstn_ref = 1'b1;
        repeat (16777220) @(negedge clk_ref);
        // 50 MHz / 100 MHz * 65536 = 32768；允许首窗初始化和跨域量化误差。
        if (ratio_q < 32766 || ratio_q > 32770)
            $fatal(1, "Wrong frequency ratio: %d", ratio_q);
        if (measured_edges < 8000000) $fatal(1, "Full measurement interval was not simulated");
        $display("PASS tb_clk_freq_meter_cdc: ratio=%d, checked_edges=%d", ratio_q, measured_edges);
        $finish;
    end
endmodule
