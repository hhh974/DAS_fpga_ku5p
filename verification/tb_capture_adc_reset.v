`timescale 1ns / 1ps
// 检查复位的对外时间合同：清理只能在时钟沿改变输出，基础复位在停钟时仍立即断言。
module tb_capture_adc_reset;
    reg clk_adc = 1'b0;
    reg clock_run = 1'b1;
    reg base_rstn_adc = 1'b0;
    reg clear_adc = 1'b0;
    wire capture_rstn_adc;
    integer checks = 0;

    always #2 begin
        if (clock_run) clk_adc = !clk_adc;
        else clk_adc = 1'b0;
    end

    capture_adc_reset dut (
        .clk_adc           (clk_adc          ),
        .base_rstn_adc     (base_rstn_adc    ),
        .clear_adc         (clear_adc        ),
        .capture_rstn_adc  (capture_rstn_adc )
    );

    task expect_level;
        input expected;
        begin
            #0.1;
            if (capture_rstn_adc !== expected)
                $fatal(1, "reset contract at %t: expected %b, got %b", $time, expected, capture_rstn_adc);
            checks = checks + 1;
        end
    endtask

    initial begin
        expect_level(0);
        @(negedge clk_adc); #0.3; base_rstn_adc = 1;
        expect_level(0);
        @(posedge clk_adc); expect_level(1);

        // 模拟 XPM 的寄存输出在本时钟沿后变化：本级下一沿才响应，不能组合传播。
        @(posedge clk_adc); clear_adc <= 1;
        expect_level(1);
        @(posedge clk_adc); expect_level(0);
        repeat (5) begin @(posedge clk_adc); expect_level(0); end
        @(posedge clk_adc); clear_adc <= 0;
        expect_level(0);
        @(posedge clk_adc); expect_level(1);

        // 两个时钟沿之间的短暂输入变化不能在 FIFO 复位端产生组合脉冲。
        @(negedge clk_adc); #0.3; clear_adc = 1;
        expect_level(1);
        #0.3; clear_adc = 0; expect_level(1);
        @(posedge clk_adc); expect_level(1);

        // 时钟停止后基础复位仍须立即断言，恢复基础电平不能异步解除采集复位。
        @(negedge clk_adc); clock_run = 0;
        #3; base_rstn_adc = 0; expect_level(0);
        #3; base_rstn_adc = 1; expect_level(0);
        #8; expect_level(0);
        clock_run = 1;
        @(posedge clk_adc); expect_level(1);

        // INIT 与基础复位交叠：任何仍有效的清理条件都必须保持复位。
        @(posedge clk_adc); clear_adc <= 1;
        @(posedge clk_adc); expect_level(0);
        #0.4; base_rstn_adc = 0; clear_adc = 0; expect_level(0);
        @(negedge clk_adc); clear_adc = 1; base_rstn_adc = 1;
        repeat (4) begin @(posedge clk_adc); expect_level(0); end
        @(posedge clk_adc); clear_adc <= 0; expect_level(0);
        @(posedge clk_adc); expect_level(1);

        $display("PASS capture ADC reset: %0d checks, INIT edge isolation, stopped-clock assertion and overlap", checks);
        $finish;
    end

    initial begin
        #10000;
        $fatal(1, "reset test timeout");
    end
endmodule
