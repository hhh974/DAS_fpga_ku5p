`timescale 1ns/1ps
// 独立检查配置算法：用仿真原生64位算术作黄金值，不复制RTL移位除法/乘法。
module tb_window_config;
    reg host_clk=0, ui_clk=0, clk_adc=0;
    always #2.503 host_clk=~host_clk;
    always #1.501 ui_clk=~ui_clk;
    always #2 clk_adc=~clk_adc;
    reg rstn=0,start_command=0,stop_command=0;
    reg [31:0] requested_samples=5000,requested_delay=0,produced=0;
    wire busy,ready,empty,apply_config,enable_adc,error,busy_ui;
    wire [31:0] status,samples_ui,stride,count,first_addr,last_addr;
    wire [31:0] samples_adc,delay_adc,count_adc;
    capture_window_config dut (
        .host_clk(host_clk), .host_rstn(rstn),
        .start_command(start_command), .stop_command(stop_command),
        .cfg_samples_host(requested_samples), .cfg_delay_host(requested_delay),
        .busy_host(busy), .ready_host(ready), .empty_host(empty), .status_host(status),
        .ui_clk(ui_clk), .ui_rstn(rstn), .ready_ui(rstn), .idle_ui(1'b1),
        .produced_ui(produced), .consumed_ui(produced), .fault_status_ui(8'd0),
        .armed_ui(1'b0), .overrun_ui(1'b0), .cfg_apply_ui(apply_config),
        .samples_ui(samples_ui), .slot_bytes_ui(stride), .slot_count_ui(count),
        .first_addr_ui(first_addr), .last_addr_ui(last_addr),
        .config_error_ui(error), .config_busy_ui(busy_ui),
        .clk_adc(clk_adc), .enable_adc(enable_adc),
        .samples_adc(samples_adc), .delay_adc(delay_adc), .slot_count_adc(count_adc)
    );
    integer checked=0;
    task check_geometry;
        input [31:0] samples,delay;
        input [63:0] logical_frame;
        reg [63:0] expected_stride,expected_count,expected_first,expected_last;
        begin
            expected_stride=samples*64'd4;
            expected_count=64'h7ff00000/expected_stride;
            expected_first=64'h00100000+(logical_frame%expected_count)*expected_stride;
            expected_last=64'h00100000+(expected_count-1)*expected_stride;
            @(negedge ui_clk); produced=logical_frame[31:0];
            repeat(5) @(negedge ui_clk);
            @(negedge host_clk); requested_samples=samples; requested_delay=delay; start_command=1;
            @(negedge host_clk); start_command=0;
            wait(apply_config); #0.1;
            if(samples_ui!==samples||stride!==expected_stride[31:0]||count!==expected_count[31:0]||
               first_addr!==expected_first[31:0]||last_addr!==expected_last[31:0])
                $fatal(1,"Geometry N=%d k=%h got stride/count/first/last=%h/%h/%h/%h",samples,logical_frame,stride,count,first_addr,last_addr);
            wait(enable_adc); repeat(3) @(negedge clk_adc);
            if(samples_adc!==samples||delay_adc!==delay||count_adc!==expected_count[31:0]) $fatal(1,"ADC config CDC payload");
            @(negedge host_clk); stop_command=1;
            @(negedge host_clk); stop_command=0;
            wait(!busy); repeat(4) @(negedge host_clk);
            if(enable_adc||error) $fatal(1,"Configuration did not stop cleanly");
            checked=checked+1;
        end
    endtask
    initial begin
        repeat(40) @(negedge host_clk); rstn=1;
        wait(ready&&empty);
        check_geometry(5000,0,0);
        check_geometry(8,1,64'hfffffffe);
        check_geometry(251200,32'hffffffff,64'hffffffff);
        check_geometry(5000,13,64'h100000000);
        check_geometry(8,0,64'h100000001);
        check_geometry(251200,0,64'h100000002);
        $display("PASS: %0d full-2GiB geometry configurations, maximum delay and cumulative 32-bit cursor wrap",checked);
        $finish;
    end
    initial begin #100000; $fatal(1,"Configuration watchdog"); end
endmodule
