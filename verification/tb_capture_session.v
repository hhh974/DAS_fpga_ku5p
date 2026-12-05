`timescale 1ns/1ps
module tb_capture_session;
    reg host_clk=0, ui_clk=0, adc_clk=0;
    always #2 host_clk=~host_clk;
    always #1.5 ui_clk=~ui_clk;
    reg adc_clock_enable=1;
    always #2.1 if(adc_clock_enable) adc_clk=~adc_clk;
    reg host_rstn=0, ui_rstn=0, request=0;
    reg [231:0] payload=0;
    wire busy, valid_host, pause_ui, clear_ui, clear_host, clear_adc;
    wire [895:0] response;
    wire [63:0] consumed;
    reg [63:0] produced=0;
    reg stopped=1, capture_idle=1, cursor_idle=1, mailbox_idle=1;
    reg [31:0] flags=1;
    reg [31:0] data_mode=0;
    reg clear_seen=0;
    always @(posedge ui_clk) if(clear_ui) begin produced<=0; clear_seen<=1; end
    capture_session_control #(.TIMEOUT_CYCLES(250),.EXTENDED_CONFIG(1)) dut (
        .data_mode(data_mode),
        .host_clk(host_clk),.host_rstn(host_rstn),.request(request),.request_payload(payload),
        .busy(busy),.response(response),.ui_clk(ui_clk),.ui_rstn(ui_rstn),.adc_clk(adc_clk),
        .stopped(stopped),.capture_idle(capture_idle),.cursor_idle(cursor_idle),
        .mailbox_idle(mailbox_idle),.ring_ready(1'b1),.produced(produced),.flags(flags),
        .samples(32'd5000),.delay_cycles(32'd25),.stride(32'd5024),.slots(32'd427236),
        .consumed(consumed),.valid_host(valid_host),.pause_ui(pause_ui),
        .clear_ui(clear_ui),.clear_host(clear_host),.clear_adc(clear_adc)
    );
    integer req_number=0;
    task transact;
        input [7:0] op;
        input [127:0] token;
        input [63:0] ack;
        input [31:0] expected;
        begin
            wait(!busy); repeat(3) @(negedge host_clk);
            req_number=req_number+1;
            payload={req_number[31:0],op,ack,token};request=1;
            @(negedge host_clk);request=0;
            wait(busy);wait(!busy);
            if(response[95:64]!==req_number || response[127:96]!==expected)
                $fatal(1,"bad reply req_number/result seq=%d response=%h",req_number,response);
            if(response[63:32]!==3 || response[639:608]!== (flags[14] ? 32'd500000000 : 32'd125000000))
                $fatal(1,"snapshot version or atomic sample rate mismatch");
        end
    endtask
    reg [895:0] frozen;
    initial begin
        #40;host_rstn=1;ui_rstn=1;#80;
        transact(1,0,0,0);
        if(response[607:576]!==0) $fatal(1,"boot must be invalid");
        flags[14]=1;data_mode=1;transact(1,0,0,0);
        data_mode=2;transact(1,0,0,0);
        if(response[575:544]!==2 || response[671:640]!==2 || response[703:672]!==3 ||
           response[735:704]!==1 || response[767:736]!==1 || response[799:768]!==500000000 ||
           response[831:800]!==20000 || response[863:832]!==14 || response[895:864]!==16)
            $fatal(1,"V3 XY metadata fields");
        flags[14]=0;data_mode=0;transact(1,0,0,0);
        transact(2,128'h1111,0,0);
        if(!valid_host || response[383:256]!==128'h1111 || !clear_seen) $fatal(1,"init failed");
        @(negedge ui_clk);produced=64'h00000001_00000005;
        transact(1,0,0,0);
        if(response[191:128]!==64'h00000001_00000005) $fatal(1,"64-bit snapshot truncated");
        frozen=response;
        @(negedge ui_clk);produced=64'h00000001_00000009;
        repeat(15) @(posedge host_clk);
        if(response!==frozen) $fatal(1,"snapshot was not frozen");
        transact(3,128'h2222,64'h100000009,3);
        if(consumed!=0) $fatal(1,"stale session ACK advanced C");
        transact(3,128'h1111,64'h10000000a,4);
        transact(3,128'h1111,64'h100000009,0);
        if(consumed!==produced) $fatal(1,"valid ACK failed");
        stopped=0;
        transact(2,128'h2222,0,1);
        if(consumed!==produced) $fatal(1,"busy INIT modified counters");
        stopped=1;
        @(negedge ui_clk);produced=produced+1;
        transact(2,128'h2222,0,1);
        transact(3,128'h1111,64'h10000000a,0);
        mailbox_idle=0;
        transact(2,128'h2222,0,6);
        if(!valid_host || consumed!==produced) $fatal(1,"timeout must preserve old session");
        // U_CHECK通过后，最后邮箱应答在安静屏障期间才报错。
        clear_seen=0;
        fork
            transact(2,128'h2222,0,1);
            begin
                wait(pause_ui);
                repeat(3) @(negedge ui_clk);
                flags[15]=1;mailbox_idle=1;
            end
        join
        if(clear_seen || !valid_host || consumed!==produced || response[383:256]!==128'h1111)
            $fatal(1,"Late mailbox fault cleared old session");
        transact(3,128'h1111,produced,7);
        // 单元激励解除注入；实际系统此位只允许基础硬件复位清除。
        flags[15]=0;
        mailbox_idle=1;
        transact(2,128'h2222,0,0);
        if(produced!=0 || consumed!=0 || response[383:256]!==128'h2222) $fatal(1,"new session failed");
        produced=100;
        transact(3,128'h1111,100,3);
        if(consumed!=0) $fatal(1,"old ACK accepted after init");
        transact(3,128'h2222,100,0);
        produced=101;flags[4]=1;
        transact(3,128'h2222,101,0); // 源错误但已停止排空，可以确认可信已发布前缀
        transact(2,128'h3333,0,1);
        flags[4]=0;
        transact(3,128'h2222,99,4);
        transact(2,128'h2222,0,2);
        fork
            transact(2,128'h3333,0,1);
            begin wait(dut.ui_state==5);@(negedge ui_clk);flags[15]=1;end
        join
        if(valid_host || response[383:256]===128'h3333)
            $fatal(1,"Reinitialization error published a new session ID");
        flags[15]=0;
        // PCIe域复位必须使旧会话失效，重新初始化后才允许确认。
        wait(!busy);repeat(10) @(negedge host_clk);
        host_rstn=0;repeat(20) @(negedge host_clk);
        if(valid_host) $fatal(1,"host reset left old session valid");
        host_rstn=1;req_number=0;repeat(20) @(negedge host_clk);
        transact(1,0,0,0);
        if(response[607:576]!==0) $fatal(1,"snapshot failed to report invalid session");
        transact(2,128'h3333,0,0);
        adc_clock_enable=0;
        transact(2,128'h4444,0,6);
        if(valid_host || !clear_ui) $fatal(1,"missing ADC clock must leave acquisition invalid and held clear");
        $display("PASS tb_capture_session coherent counters, nonce, drain rejection, ACK and timeout");
        $finish;
    end
    initial begin #100000; $fatal(1,"test timeout"); end
endmodule
