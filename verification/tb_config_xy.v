`timescale 1ns/1ps
// 独立检查配置算法：用仿真原生64位算术作黄金值，不复制RTL移位除法/乘法。
module tb_config_xy;
    reg host_clk=0, ui_clk=0, clk_adc=0;
    always #2.503 host_clk=~host_clk;
    always #1.501 ui_clk=~ui_clk;
    always #2 clk_adc=~clk_adc;
    reg rstn=0,start_command=0,stop_command=0;
    reg [31:0] requested_samples=5000,requested_delay=0,produced=0;
    reg requested_raw=0,has_unread=0;
    reg [31:0] requested_mode=0;
    reg [63:0] produced_full=0,consumed_full=0;
    reg [7:0] faults=0;
    wire [31:0] committed_delay,mode_ui;
    wire [1:0] mode_adc;
    wire [223:0] group_value;
    reg [223:0] old_group,new_group,snapshot;
    reg monitor=0;
    always @(posedge ui_clk) begin
        snapshot<=group_value;
        if(monitor && group_value!==old_group && group_value!==new_group)
            $fatal(1,"Mixed configuration at snapshot edge: %h",group_value);
    end
    wire raw_ui,raw_adc;
    wire busy,ready,empty,apply_config,enable_adc,error,busy_ui;
    wire [31:0] status,samples_ui,stride,count,first_addr,last_addr;
    wire [31:0] samples_adc,delay_adc,count_adc;
    assign group_value={mode_ui,samples_ui,committed_delay,stride,count,first_addr,last_addr};
    capture_window_config #(.EXTENDED_CONFIG(1)) dut (
        .host_clk(host_clk), .host_rstn(rstn),
        .start_command(start_command), .stop_command(stop_command),
        .cfg_samples_host(requested_samples), .cfg_delay_host(requested_delay),
        .cfg_mode_host(requested_mode), .mode_ui(mode_ui), .mode_adc(mode_adc),
        .produced_total_ui(produced_full), .consumed_total_ui(consumed_full),
        .session_delay(committed_delay), .cfg_raw_adc_host(requested_raw), .raw_adc_ui(raw_ui), .raw_adc_adc(raw_adc),
        .busy_host(busy), .ready_host(ready), .empty_host(empty), .status_host(status),
        .ui_clk(ui_clk), .ui_rstn(rstn), .ready_ui(rstn), .idle_ui(1'b1),
        .produced_ui(produced), .consumed_ui(produced-(has_unread?32'd1:32'd0)), .fault_status_ui(faults),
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
        input [31:0] raw_mode;
        reg [63:0] expected_stride,expected_count,expected_first,expected_last;
        begin
            expected_stride=raw_mode==2 ? samples*64'd4 : raw_mode==1 ? ((samples*64'd2+31)/32)*32 : ((samples+64'd31)/32)*32;
            expected_count=64'h7ff00000/expected_stride;
            expected_first=64'h00100000+(logical_frame%expected_count)*expected_stride;
            expected_last=64'h00100000+(expected_count-1)*expected_stride;
            @(negedge ui_clk); produced=logical_frame[31:0];produced_full=logical_frame;consumed_full=logical_frame;
            repeat(5) @(negedge ui_clk);
            old_group=group_value;
            new_group={raw_mode,samples,delay,expected_stride[31:0],expected_count[31:0],expected_first[31:0],expected_last[31:0]};
            monitor=1;
            @(negedge host_clk); requested_mode=raw_mode;requested_samples=samples; requested_delay=delay; requested_raw=raw_mode; start_command=1;
            @(negedge host_clk); start_command=0; requested_raw=!raw_mode;requested_mode=32'hdeadbeef; // 源配置改变不能撕裂已锁定载荷
            wait(apply_config); #0.1;
            if(samples_ui!==samples||stride!==expected_stride[31:0]||count!==expected_count[31:0]||
               first_addr!==expected_first[31:0]||last_addr!==expected_last[31:0]||(raw_ui!==(raw_mode!=0)) || mode_ui!==raw_mode || committed_delay!==delay)
                $fatal(1,"Geometry N=%d k=%h got stride/count/first/last=%h/%h/%h/%h",samples,logical_frame,stride,count,first_addr,last_addr);
            wait(enable_adc); repeat(3) @(negedge clk_adc);
            if(samples_adc!==samples||delay_adc!==delay||count_adc!==expected_count[31:0]||(raw_adc!==(raw_mode!=0)) || mode_adc!==raw_mode[1:0]) $fatal(1,"ADC config CDC payload");
            @(negedge host_clk); stop_command=1;
            @(negedge host_clk); stop_command=0;
            wait(!busy); repeat(4) @(negedge host_clk);
            if(enable_adc||error) $fatal(1,"Configuration did not stop cleanly");
            monitor=0;checked=checked+1;
        end
    endtask
    task rejected_start;
        begin
            old_group=group_value;
            @(negedge host_clk);start_command=1;
            @(negedge host_clk);start_command=0;
            wait(error);
            if(enable_adc || group_value!==old_group) $fatal(1,"Rejected config mutated committed group");
            @(negedge host_clk);stop_command=1;
            @(negedge host_clk);stop_command=0;
            wait(!busy);repeat(5) @(negedge host_clk);
        end
    endtask
    initial begin
        repeat(40) @(negedge host_clk);rstn=1;wait(ready&&empty);
        check_geometry(5000,0,0,0);
        check_geometry(5000,250,64'h100000064,2);
        check_geometry(8,1,64'h100000065,2);
        check_geometry(16,3,64'hfffffffffffffffe,2);
        check_geometry(24,4,64'hffffffffffffffff,2);
        check_geometry(251200,32'hffffffff,0,2);
        check_geometry(5000,0,100,2);
        requested_mode=2;requested_samples=5000;requested_delay=250;
        consumed_full=98;rejected_start(); // 普通未读帧：D也属于格式时间坐标
        consumed_full=100;produced_full=64'h100000064;rejected_start(); // 低32位相等仍不能改D
        produced_full=100;consumed_full=100;
        requested_mode=32'h10000002;rejected_start();
        requested_mode=2;
        // 算术开始后才出现写错误，唯一提交边沿必须复核。
        fork
            rejected_start();
            begin wait(dut.ui_state==14);@(negedge ui_clk);faults=8'h80;end
        join
        faults=0;
        check_geometry(5000,250,100,2);
        check_geometry(8,0,101,1);
        check_geometry(24,0,102,0);
        $display("PASS config XY: full64 modulo, atomic snapshots every edge, delay unread guard, invalid mode, late fault");
        $finish;
    end
    initial begin #150000;$fatal(1,"XY config watchdog");end
endmodule
