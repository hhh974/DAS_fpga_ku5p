`timescale 1ns / 1ps
// 使用真实 XPM CDC 和 FIFO 仿真网表；仅 DDR/FDMA 对端为可控行为模型。
// 黄金样点由原始外部脉冲时刻和采样周期计算，不使用 DUT 的窗口计数器生成。
module tb_window_capture;
    localparam [31:0] BASE = 32'h00100000;
    localparam [31:0] CAPACITY = 32'd753600; // 最大幅相三槽、最大原始一槽，验证余量和回卷
    reg host_clk=0, ui_clk=0, clk_adc=0;
    always #2.501 host_clk=~host_clk;
    always #1.501 ui_clk=~ui_clk;
    always #2 clk_adc=~clk_adc;
    reg host_rstn=0, ui_rstn=0, rstn_adc=0;
    reg sync_fpga=0, valid=1;
    reg raw_adc_valid=0;
    reg [13:0] raw_adc_sample0=0,raw_adc_sample1=1;
    reg [15:0] mag0=0, ph0=0, mag1=1, ph1=0;
    integer adc_cycle=0;
    always @(posedge clk_adc) adc_cycle=adc_cycle+1;
    always @(negedge clk_adc) begin
        mag0=(adc_cycle+1)*2; mag1=(adc_cycle+1)*2+1;
        raw_adc_sample0=(adc_cycle+1)*2; raw_adc_sample1=(adc_cycle+1)*2+1;
        ph0=mag0^16'ha500; ph1=mag1^16'h5a00;
    end

    // AXI-Lite 主机，不假定 AW 与 W 同周期。
    reg [11:0] awaddr=0, araddr=0;
    reg awvalid=0, wvalid=0, bready=0, arvalid=0, rready=0;
    reg [31:0] wdata=0; reg [3:0] wstrb=0;
    wire awready,wready,bvalid,arready,rvalid;
    wire [1:0] bresp,rresp; wire [31:0] rdata;
    wire start_command,stop_command;
    wire [31:0] cfg_samples_host,cfg_delay_host,status_host;
    wire busy_host,ready_host,empty_host;
    wire cfg_raw_adc_host,raw_adc_ui,raw_adc_adc;
    axi_lite_reg_slave_lite_v1_0_S00_AXI regs (
        .S_AXI_ACLK(host_clk), .S_AXI_ARESETN(host_rstn),
        .S_AXI_AWADDR(awaddr), .S_AXI_AWPROT(3'd0), .S_AXI_AWVALID(awvalid), .S_AXI_AWREADY(awready),
        .S_AXI_WDATA(wdata), .S_AXI_WSTRB(wstrb), .S_AXI_WVALID(wvalid), .S_AXI_WREADY(wready),
        .S_AXI_BRESP(bresp), .S_AXI_BVALID(bvalid), .S_AXI_BREADY(bready),
        .S_AXI_ARADDR(araddr), .S_AXI_ARPROT(3'd0), .S_AXI_ARVALID(arvalid), .S_AXI_ARREADY(arready),
        .S_AXI_RDATA(rdata), .S_AXI_RRESP(rresp), .S_AXI_RVALID(rvalid), .S_AXI_RREADY(rready),
        .capture_start(start_command), .capture_stop(stop_command),
        .window_samples(cfg_samples_host), .trigger_delay(cfg_delay_host),
        .capture_raw_adc(cfg_raw_adc_host),
        .capture_busy(busy_host), .capture_ready(ready_host), .capture_empty(empty_host), .capture_status(status_host)
    );
    wire cfg_apply_ui,enable_adc,config_error_ui,config_busy_ui;
    wire [31:0] samples_ui,slot_bytes_ui,slot_count_ui,first_addr_ui,last_addr_ui;
    wire [31:0] samples_adc,delay_adc,slot_count_adc,produced_ui,consumed_ui;
    wire armed_ui,overrun_ui,ready_ui,idle_ui;
    wire fifo_overflow,sample_gap,capture_active,write_timeout,ring_full;
    wire [1:0] writer_state;
    wire ack_error,mailbox_read_timeout,mailbox_write_timeout;
    capture_window_config #(.DATA_BYTES(CAPACITY)) control (
        .host_clk(host_clk), .host_rstn(host_rstn), .start_command(start_command), .stop_command(stop_command),
        .cfg_samples_host(cfg_samples_host), .cfg_delay_host(cfg_delay_host),
        .cfg_raw_adc_host(cfg_raw_adc_host), .raw_adc_ui(raw_adc_ui), .raw_adc_adc(raw_adc_adc),
        .busy_host(busy_host), .ready_host(ready_host), .empty_host(empty_host), .status_host(status_host),
        .ui_clk(ui_clk), .ui_rstn(ui_rstn), .ready_ui(ready_ui), .idle_ui(idle_ui),
        .produced_ui(produced_ui), .consumed_ui(consumed_ui),
        .fault_status_ui({1'b0,mailbox_write_timeout,mailbox_read_timeout,ack_error,ring_full,write_timeout,sample_gap,fifo_overflow}),
        .armed_ui(armed_ui), .overrun_ui(overrun_ui), .cfg_apply_ui(cfg_apply_ui),
        .samples_ui(samples_ui), .slot_bytes_ui(slot_bytes_ui), .slot_count_ui(slot_count_ui),
        .first_addr_ui(first_addr_ui), .last_addr_ui(last_addr_ui),
        .config_error_ui(config_error_ui), .config_busy_ui(config_busy_ui),
        .clk_adc(clk_adc), .enable_adc(enable_adc), .samples_adc(samples_adc), .delay_adc(delay_adc), .slot_count_adc(slot_count_adc)
    );
    wire [31:0] data_waddr; wire [15:0] data_wsize; wire [255:0] data_wdata;
    wire data_wareq,data_wvalid,data_wbusy,data_wready;
    window_capture_writer #(.STALL_CYCLES(40000)) dut (
        .clk_adc(clk_adc), .rstn_adc(rstn_adc), .enable(enable_adc), .sync_fpga(sync_fpga),
        .cfg_samples_adc(samples_adc), .cfg_delay_adc(delay_adc), .cfg_slot_count_adc(slot_count_adc),
        .valid(valid), .mag0(mag0), .ph0(ph0), .mag1(mag1), .ph1(ph1),
        .cfg_raw_adc_adc(raw_adc_adc), .raw_adc_valid(raw_adc_valid),
        .raw_adc_sample0(raw_adc_sample0), .raw_adc_sample1(raw_adc_sample1),
        .ui_clk(ui_clk), .ui_rstn(ui_rstn), .consumed_blocks_ui(consumed_ui),
        .cfg_apply_ui(cfg_apply_ui), .cfg_samples_ui(samples_ui), .cfg_slot_bytes_ui(slot_bytes_ui),
        .cfg_first_addr_ui(first_addr_ui), .cfg_last_addr_ui(last_addr_ui),
        .fdma_waddr(data_waddr), .fdma_wsize(data_wsize), .fdma_wareq(data_wareq),
        .fdma_wdata(data_wdata), .fdma_wvalid(data_wvalid), .fdma_wbusy(data_wbusy), .fdma_wready(data_wready),
        .st_frame_wr_cnt(produced_ui), .st_fifo_overflow(fifo_overflow), .st_sample_gap(sample_gap),
        .st_capture_active(capture_active), .st_write_timeout(write_timeout), .st_ring_full(ring_full),
        .st_idle(idle_ui), .st_writer_state(writer_state), .st_armed(armed_ui), .st_trigger_overrun(overrun_ui)
    );
    wire [31:0] meta_waddr,fdma_raddr;
    wire [255:0] meta_wdata; wire meta_wareq,meta_wvalid,meta_wbusy,meta_wready;
    wire fdma_rareq,fdma_rready; wire [15:0] fdma_rsize;
    reg fdma_rbusy=0; reg [255:0] ack_memory=0,status_memory=0,read_snapshot=0;
    integer read_phase=0;
    wire fdma_rvalid=fdma_rbusy && read_phase==1;
    capture_ring_manager #(.WINDOW_MODE(1), .POLL_CYCLES(9), .TIMEOUT_CYCLES(300000)) manager (
        .clk(ui_clk), .rstn(ui_rstn), .produced_blocks(produced_ui), .capture_active(capture_active), .capture_idle(idle_ui),
        .command_sequence(16'd0), .capture_faults({ring_full,write_timeout,sample_gap,fifo_overflow}),
        .window_slot_bytes(slot_bytes_ui), .window_slot_count(slot_count_ui),
        .window_flags({raw_adc_ui,config_busy_ui,config_error_ui,overrun_ui,armed_ui}),
        .consumed_blocks(consumed_ui), .ready(ready_ui), .ack_error(ack_error),
        .read_timeout(mailbox_read_timeout), .write_timeout(mailbox_write_timeout),
        .meta_waddr(meta_waddr), .meta_wareq(meta_wareq), .meta_wdata(meta_wdata),
        .meta_wvalid(meta_wvalid), .meta_wbusy(meta_wbusy), .meta_wready(meta_wready),
        .fdma_raddr(fdma_raddr), .fdma_rareq(fdma_rareq), .fdma_rsize(fdma_rsize),
        .fdma_rready(fdma_rready), .fdma_rbusy(fdma_rbusy), .fdma_rdata(read_snapshot), .fdma_rvalid(fdma_rvalid)
    );
    wire [31:0] fdma_waddr; wire [15:0] fdma_wsize; wire [255:0] fdma_wdata;
    wire fdma_wareq,fdma_wvalid,fdma_wready; reg fdma_wbusy=0;
    fdma_write_arbiter arbiter (
        .clk(ui_clk), .rstn(ui_rstn),
        .data_waddr(data_waddr), .data_wsize(data_wsize), .data_wareq(data_wareq),
        .data_wdata(data_wdata), .data_wvalid(data_wvalid), .data_wbusy(data_wbusy), .data_wready(data_wready),
        .meta_waddr(meta_waddr), .meta_wareq(meta_wareq), .meta_wdata(meta_wdata),
        .meta_wvalid(meta_wvalid), .meta_wbusy(meta_wbusy), .meta_wready(meta_wready),
        .fdma_waddr(fdma_waddr), .fdma_wsize(fdma_wsize), .fdma_wareq(fdma_wareq),
        .fdma_wdata(fdma_wdata), .fdma_wvalid(fdma_wvalid), .fdma_wbusy(fdma_wbusy), .fdma_wready(fdma_wready)
    );

    // 每帧的期望首点/长度来自激励，FDMA数据从第一个字节逐点核对。
    integer expected_cycle[0:255],expected_samples[0:255];
    integer expected_raw[0:255],expected_stride[0:255];
    integer expected_frames=0,transactions=0,commits=0,word_index=0;
    integer write_phase=0,response_delay=0,ui_cycles=0,checked_beats=0,j,sample_number;
    reg [31:0] current_addr=0; reg [15:0] current_size=0;
    reg [255:0] mailbox_pending=0,expected_beat;
    reg [15:0] expected_mag,expected_phase;
    reg [13:0] expected_raw_code;
    reg inject_stall=0,check_data=1;
    assign fdma_wready=fdma_wbusy && write_phase==1 && !inject_stall && (ui_cycles%7!=0);
    always @(posedge ui_clk) begin
        ui_cycles=ui_cycles+1;
        if (ui_rstn) begin
            if (produced_ui>commits) $fatal(1,"Published before DDR response");
            if (ack_error||mailbox_read_timeout||mailbox_write_timeout) $fatal(1,"Mailbox protocol failure ack=%b read=%b write=%b",ack_error,mailbox_read_timeout,mailbox_write_timeout);
            case(write_phase)
                0: if(fdma_wareq) begin
                    current_addr=fdma_waddr; current_size=fdma_wsize; word_index=0;
                    if(current_addr>=BASE && check_data) begin
                        if(transactions>=expected_frames) $fatal(1,"Unexpected window transaction");
                        if(current_size!=expected_stride[transactions]/32) $fatal(1,"Window beat count");
                        if(current_addr!==BASE+(transactions%(CAPACITY/expected_stride[transactions]))*expected_stride[transactions])
                            $fatal(1,"Dense ring address: frame %d addr %h",transactions,current_addr);
                    end
                    fdma_wbusy<=1; write_phase=1;
                end
                1: if(fdma_wvalid&&fdma_wready) begin
                    if(fdma_waddr!==current_addr||fdma_wsize!==current_size) $fatal(1,"Unstable transaction geometry");
                    if(current_addr>=BASE && check_data) begin
                        expected_beat=0;
                        if(expected_raw[transactions]) begin
                            for(j=0;j<16;j=j+1) begin
                                if(word_index*16+j < expected_samples[transactions]) begin
                                    expected_raw_code=expected_cycle[transactions]*2+word_index*16+j;
                                    expected_beat[j*16+:16]={{2{expected_raw_code[13]}},expected_raw_code};
                                end
                            end
                        end else begin
                            for(j=0;j<8;j=j+1) begin
                                if(word_index*8+j < expected_samples[transactions]/4) begin
                                    sample_number=expected_cycle[transactions]*2+(word_index*8+j)*4;
                                    expected_mag=sample_number;
                                    expected_phase=expected_mag^16'ha500;
                                    expected_beat[j*32+:32]={expected_phase,expected_mag};
                                end
                            end
                        end
                        if(fdma_wdata!==expected_beat) $fatal(1,"Sample mismatch frame=%d beat=%d actual=%h expected=%h",transactions,word_index,fdma_wdata,expected_beat);
                        checked_beats=checked_beats+1;
                    end
                    mailbox_pending=fdma_wdata;
                    word_index=word_index+1;
                    if(word_index==current_size) begin write_phase=2; response_delay=8; end
                end
                2: begin
                    if(response_delay!=0) response_delay=response_delay-1;
                    else begin
                        if(current_addr==0) ack_memory=mailbox_pending;
                        else if(current_addr==32'h20) begin
                            status_memory=mailbox_pending;
                            if(status_memory[63:32] !== (status_memory[238] ? 32'd3 : 32'd6))
                                $fatal(1,"Mode/version snapshot mismatch");
                        end else begin
                            transactions=transactions+1;
                            if(check_data) commits=commits+1;
                        end
                        fdma_wbusy<=0; write_phase=0;
                    end
                end
            endcase
            case(read_phase)
                0: if(fdma_rareq) begin
                    if(fdma_raddr!=0||fdma_rsize!=1) $fatal(1,"ACK read geometry");
                    read_snapshot=ack_memory; fdma_rbusy<=1; read_phase=1;
                end
                1: if(fdma_rready&&fdma_rvalid) read_phase=2;
                2: begin fdma_rbusy<=0; read_phase=0; end
            endcase
        end
    end

    task write_reg;
        input [11:0] address; input [31:0] value; input [3:0] strobe;
        input integer order; input [1:0] response;
        begin
            fork
                begin
                    @(negedge host_clk); if(order==2) repeat(3) @(negedge host_clk);
                    awaddr=address; awvalid=1;
                    @(posedge host_clk); while(!awready) @(posedge host_clk);
                    @(negedge host_clk); awvalid=0;
                end
                begin
                    @(negedge host_clk); if(order==1) repeat(3) @(negedge host_clk);
                    wdata=value; wstrb=strobe; wvalid=1;
                    @(posedge host_clk); while(!wready) @(posedge host_clk);
                    @(negedge host_clk); wvalid=0;
                end
            join
            wait(bvalid); repeat(3) begin
                @(negedge host_clk);
                if(!bvalid||bresp!==response) $fatal(1,"AXIL write response addr=%h got=%b expected=%b",address,bresp,response);
            end
            bready=1; @(negedge host_clk); bready=0;
        end
    endtask
    task read_reg;
        input [11:0] address; input [31:0] value; input [1:0] response;
        begin
            @(negedge host_clk); araddr=address; arvalid=1;
            @(posedge host_clk); while(!arready) @(posedge host_clk);
            @(negedge host_clk); arvalid=0;
            wait(rvalid); repeat(4) begin
                @(negedge host_clk);
                if(!rvalid||rdata!==value||rresp!==response) $fatal(1,"AXIL read addr=%h got=%h",address,rdata);
            end
            rready=1; @(negedge host_clk); rready=0;
        end
    endtask
    task pulse;
        input integer expect_window; input integer high_cycles;
        begin
            @(negedge clk_adc); sync_fpga=1;
            if(expect_window) begin
                expected_cycle[expected_frames]=adc_cycle+4+cfg_delay_host;
                expected_samples[expected_frames]=cfg_samples_host;
                expected_raw[expected_frames]=cfg_raw_adc_host;
                expected_stride[expected_frames]=cfg_raw_adc_host ? ((cfg_samples_host*2+31)/32)*32 : ((cfg_samples_host+31)/32)*32;
                expected_frames=expected_frames+1;
            end
            repeat(high_cycles) @(negedge clk_adc);
            sync_fpga=0; repeat(5) @(negedge clk_adc);
        end
    endtask
    task start_run;
        integer expected_bytes;
        begin
            write_reg(0,1,15,0,0); wait(armed_ui); repeat(5) @(negedge clk_adc);
            expected_bytes=cfg_raw_adc_host ? ((cfg_samples_host*2+31)/32)*32 : ((cfg_samples_host+31)/32)*32;
            if(slot_bytes_ui!==expected_bytes||slot_count_ui!==CAPACITY/expected_bytes) $fatal(1,"Runtime geometry calculation");
            if(raw_adc_adc!==cfg_raw_adc_host||raw_adc_ui!==cfg_raw_adc_host) $fatal(1,"Mode not bundled with START");
        end
    endtask
    task stop_run;
        begin write_reg(4,1,15,2,0); wait(!busy_host); repeat(8) @(negedge host_clk); end
    endtask
    task ack_all;
        begin
            wait(produced_ui==expected_frames);
            @(negedge ui_clk); ack_memory={160'd0,produced_ui,32'd1,32'h314b4341};
            wait(consumed_ui==produced_ui); wait(empty_host);
        end
    endtask

    integer initial_frames;
    integer test_length;
    integer fault_mode;
    reg [31:0] test_mode[0:0];
    initial begin
        $readmemh("window_test_mode.mem",test_mode);
        $display("RUN: window capture mode=%0d",test_mode[0]);
        repeat(40) @(negedge clk_adc); rstn_adc=1; ui_rstn=1; host_rstn=1;
        wait(ready_host&&empty_host);
        fault_mode=test_mode[0];
        if(test_mode[0]>=5 && test_mode[0]<=8) begin
            fault_mode=test_mode[0]-4;
            raw_adc_valid=1; valid=0;
            write_reg(20,1,15,0,0);

        end
        if (fault_mode==1) begin
            check_data=0;
            start_run(); pulse(1,2);
            repeat(8) @(negedge clk_adc);
            if(cfg_raw_adc_host) raw_adc_valid=0; else valid=0;
            @(negedge clk_adc);
            if(cfg_raw_adc_host) raw_adc_valid=1; else valid=1;
            wait(sample_gap); stop_run();
            if(produced_ui!=0||fifo_overflow||write_timeout) $fatal(1,"Source gap handling");
            $display("PASS: source valid gap aborts and drains without publishing a malformed trace");
            $finish;
        end
        if (fault_mode==2) begin
            check_data=0; inject_stall=1;
            write_reg(8,251200,15,0,0); // 两种模式都使用足以填满FIFO的窗口
            start_run(); pulse(1,2); wait(fifo_overflow);
            @(negedge ui_clk); inject_stall=0;
            stop_run();
            if(produced_ui!=0||write_timeout) $fatal(1,"FIFO overflow handling");
            $display("PASS: real FIFO overflow halts capture, drains the FDMA request and suppresses publication");
            $finish;
        end
        if (fault_mode==3) begin
            check_data=0; inject_stall=1;
            write_reg(8,8,15,0,0);
            start_run(); pulse(1,2); wait(write_timeout);
            @(negedge ui_clk); inject_stall=0;
            stop_run();
            if(produced_ui!=0||fifo_overflow) $fatal(1,"FDMA timeout handling");
            $display("PASS: FDMA timeout retains the request, drains after recovery and does not publish the trace");
            $finish;
        end
        if (fault_mode==4) begin
            check_data=0;
            start_run(); pulse(1,2);
            wait(data_wbusy && writer_state==2 && word_index>4);
            @(negedge clk_adc); if(cfg_raw_adc_host) raw_adc_valid=0; else valid=0;
            @(negedge clk_adc); if(cfg_raw_adc_host) raw_adc_valid=1; else valid=1;
            wait(sample_gap); stop_run();
            if(produced_ui!=0||transactions!=1||write_timeout) $fatal(1,"In-flight source gap drain");
            $display("PASS: in-flight source gap completes the promised FDMA length without publishing the trace");
            $finish;
        end
        if (fault_mode==9) begin
            check_data=0;
            start_run(); pulse(1,2);
            while(adc_cycle < expected_cycle[0]+cfg_samples_host/2-2) @(negedge clk_adc);
            valid=0; @(negedge clk_adc); valid=1;
            wait(sample_gap); stop_run();
            if(produced_ui!=0||fifo_overflow||write_timeout) $fatal(1,"Discarded final source cycle was not checked");
            $display("PASS: final discarded source cycle remains mandatory and bad frame is not published");
            $finish;
        end
        read_reg(8,5000,0); read_reg(12,0,0); read_reg(0,0,0);
        write_reg(8,0,15,1,2); write_reg(8,9,15,2,2); write_reg(8,251208,15,0,2);
        write_reg(9,8,15,0,2); read_reg(9,0,2); write_reg(16,0,15,0,2);
        write_reg(12,32'h12345678,15,1,0); write_reg(12,32'h0000ab00,2,2,0);
        read_reg(12,32'h1234ab78,0); write_reg(12,0,15,0,0);
        pulse(0,4); repeat(40) @(negedge clk_adc);
        if(transactions!=0) $fatal(1,"Captured before START");

        // 默认窗口：不触发不采样；持续高电平只产生一次；STOP在窗口中收尾。
        start_run(); repeat(40) @(negedge clk_adc);
        if(transactions!=0) $fatal(1,"START must only arm");
        write_reg(8,8,15,0,2); write_reg(12,1,15,0,2); write_reg(0,1,15,0,2);
        pulse(1,20); stop_run();
        wait(produced_ui==1); if(transactions!=1) $fatal(1,"Default STOP window count");
        write_reg(8,8,15,0,2); // 未ACK时禁止改窗口长度
        write_reg(20,1,15,0,2); // 未ACK时同样禁止改变数据解释
        ack_all();

        // 最小窗口及1拍延迟，改变配置后仍按累计帧序号定位。
        write_reg(8,8,15,1,0); write_reg(12,1,15,2,0);
        start_run(); pulse(1,2); wait(produced_ui==expected_frames); stop_run(); ack_all();

        // 覆盖幅相末拍2/4/6点与完整拍，并跨过首个32字节边界。
        for(test_length=16;test_length<=56;test_length=test_length+8) begin
            write_reg(8,test_length,15,0,0);
            start_run(); pulse(1,2); wait(produced_ui==expected_frames); stop_run(); ack_all();
        end

        // 长延迟被STOP取消，未预留环槽，也不产生空数据帧。
        write_reg(12,32'hffffffff,15,0,0); start_run();
        initial_frames=expected_frames; pulse(0,3); stop_run();
        if(produced_ui!=initial_frames) $fatal(1,"STOP during delay emitted data");

        // 延迟13拍，第二个沿落在窗口期间：当前帧完整，之后停止接触发。
        write_reg(8,5000,15,0,0); write_reg(12,13,15,0,0);
        start_run(); pulse(1,2); repeat(30) @(negedge clk_adc); pulse(0,2);
        wait(overrun_ui); wait(produced_ui==expected_frames);
        pulse(0,2); repeat(30) @(negedge clk_adc); stop_run(); ack_all();

        // 最大502.4us窗口，三槽紧密填满，禁止覆盖；ACK本身不自动重启。
        write_reg(8,251200,15,0,0); write_reg(12,0,15,0,0);
        start_run();
        repeat(3) begin pulse(1,2); wait(produced_ui==expected_frames); end
        pulse(0,2); wait(ring_full); stop_run(); ack_all();
        start_run(); pulse(1,2); wait(produced_ui==expected_frames); stop_run(); ack_all();

        // START后立刻STOP，配置握手必须完整退出，不出现迟到的武装。
        write_reg(0,1,15,0,0); stop_run();
        repeat(100) @(negedge clk_adc);
        if(enable_adc||armed_ui||config_error_ui) $fatal(1,"Cancelled configuration rearmed");
        if(fifo_overflow||sample_gap||write_timeout) $fatal(1,"Unexpected source/write fault");

        // 原始模式：未选中的算法valid持续为0也不应产生缺拍；负数符号扩展和尾部补零逐样点比对。
        raw_adc_valid=1; valid=0;
        write_reg(20,1,1,1,0); read_reg(20,1,0);
        write_reg(8,5000,15,0,0); write_reg(12,13,15,0,0);
        start_run(); write_reg(20,0,15,0,2);
        pulse(1,2); stop_run(); wait(produced_ui==expected_frames);
        write_reg(20,0,15,0,2);
        wait(status_memory[238] && status_memory[63:32]==3);
        if(status_memory[127:96]!=10016) $fatal(1,"Raw default mailbox stride");
        ack_all();
        write_reg(8,8,15,0,0); write_reg(12,0,15,0,0);
        start_run(); pulse(1,2); wait(produced_ui==expected_frames); stop_run(); ack_all();
        write_reg(8,16,15,0,0);
        start_run(); pulse(1,2); wait(produced_ui==expected_frames); stop_run(); ack_all();
        write_reg(8,24,15,0,0);
        start_run(); pulse(1,2); wait(produced_ui==expected_frames); stop_run(); ack_all();
        write_reg(8,251200,15,0,0);
        start_run();
        repeat(1) begin pulse(1,2); wait(produced_ui==expected_frames); end
        pulse(0,2); wait(ring_full); stop_run(); ack_all();
        start_run(); pulse(1,2); wait(produced_ui==expected_frames); stop_run(); ack_all();
        // 消费完后切回幅相，四倍抽取布局和协议6必须恢复。
        write_reg(20,0,15,0,0); valid=1; raw_adc_valid=0;
        write_reg(8,5000,15,0,0);
        start_run(); pulse(1,2); wait(produced_ui==expected_frames); stop_run(); ack_all();
        wait(!status_memory[238] && status_memory[63:32]==6);
        if(fifo_overflow||sample_gap||write_timeout) $fatal(1,"Raw/polar mode transition fault");
        if(commits!=expected_frames||transactions!=expected_frames) $fatal(1,"Lost or duplicate window");
        $display("PASS: polar/raw/polar, sign extension, tail zero padding, selected-valid, START mode CDC, mode guards, 8/16/24/5000/251200 samples, STOP, ring/ACK/wrap; frames=%0d beats=%0d",commits,checked_beats);
        $finish;
    end
    initial begin
        #1;
        if (test_mode[0]==0) begin #7000000; end
        else begin #1000000; end
        $fatal(1,"Window integration timeout host=%d ui=%d adc=%d writer=%d empty=%b enable=%b busy=%b gap=%b overflow=%b timeout=%b", control.host_state,control.ui_state,dut.capture_state_adc,writer_state,dut.fifo_empty,enable_adc,busy_host,sample_gap,fifo_overflow,write_timeout);
    end
endmodule
