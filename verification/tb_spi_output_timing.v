`timescale 1ns / 1ps

// 对真实配置 SPI 检查位序及首位/中间位/末位时序，支撑仅作用于输出口的多周期约束。
module tb_spi_output_timing;
    reg clk = 1'b0;
    reg rstn = 1'b0;
    reg valid = 1'b0;
    reg [23:0] txdata = 24'd0;
    wire ready;
    wire sclk;
    wire mosi;
    reg [23:0] received = 24'd0;
    integer bit_count = 0;
    integer transfers = 0;
    integer sequence_index;
    time last_data_change = 0;
    time last_cs_fall = 0;
    time last_sclk_rise = 0;
    time last_sclk_fall = 0;

    always #5 clk = ~clk;
    ui_spi_tx #(.sys_clk_frq(100000000), .spi_clk_frq(10000000),
                .txdata_width(24), .CPOL(0), .CPHA(0)) dut (
        .I_sys_clk(clk), .I_rst_n(rstn), .I_txdata(txdata), .I_s_valid(valid),
        .O_s_ready(ready), .O_spi_clk(sclk), .O_spi_mosi(mosi)
    );

    always @(mosi) begin
        if (rstn && last_sclk_rise != 0 && ($time - last_sclk_rise) < 50)
            $fatal(1, "SPI data hold less than 50 ns");
        last_data_change = $time;
    end
    always @(negedge ready) begin
        last_cs_fall = $time;
        bit_count = 0;
        received = 0;
    end
    always @(posedge sclk) begin
        if (rstn && !ready) begin
            if (($time - last_data_change) < 50 || ($time - last_cs_fall) < 50)
                $fatal(1, "SPI data or CS setup less than 50 ns");
            if (last_sclk_fall != 0 && ($time - last_sclk_fall) < 50)
                $fatal(1, "SPI clock low pulse less than 50 ns");
            received = {received[22:0], mosi};
            bit_count = bit_count + 1;
            last_sclk_rise = $time;
        end
    end
    always @(negedge sclk) begin
        if (rstn && last_sclk_rise != 0 && ($time - last_sclk_rise) < 50)
            $fatal(1, "SPI clock high pulse less than 50 ns");
        last_sclk_fall = $time;
    end
    always @(posedge ready) begin
        if (rstn && bit_count != 0) begin
            if (($time - last_sclk_rise) < 50) $fatal(1, "SPI CS hold less than 50 ns");
            if (bit_count != 24 || received != txdata) $fatal(1, "SPI word/bit count mismatch");
            transfers = transfers + 1;
        end
    end

    initial begin
        repeat (8) @(negedge clk);
        rstn = 1'b1;
        for (sequence_index = 0; sequence_index < 32; sequence_index = sequence_index + 1) begin
            wait(ready);
            repeat ((sequence_index % 7) + 1) @(negedge clk);
            txdata = sequence_index[0] ? 24'haaaaaa : 24'h555555;
            valid = 1'b1;
            @(negedge clk); valid = 1'b0;
            wait(ready);
        end
        #1;
        if (transfers != 32) $fatal(1, "Not all SPI transactions checked");
        $display("PASS tb_spi_output_timing: 32 words, 50 ns setup/hold and clock widths");
        $finish;
    end
    initial begin
        #1000000;
        $fatal(1, "SPI output timing timeout");
    end
endmodule
