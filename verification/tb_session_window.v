`timescale 1ns / 1ps
// 使用真实 XPM CDC 和 FIFO 仿真网表；仅 DDR/FDMA 对端为可控行为模型。
// 黄金样点由原始外部脉冲时刻和采样周期计算，不使用 DUT 的窗口计数器生成。
module tb_session_window;
    localparam [31:0] BASE = 32'h00100000;
    localparam [31:0] CAPACITY = 32'd3014400; // 最大窗口恰好三槽，便于回卷/满环验证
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

    wire session_request,session_busy,session_valid,session_pause,clear_ui,clear_host,clear_adc;
    wire stopped,cursor_idle,mailbox_idle;
    wire [231:0] payload;
    wire [639:0] reply;
    wire [63:0] ptotal,ctotal;
    wire [31:0] session_delay;
    wire cr_ui=ui_rstn&&!clear_ui;
    wire cr_host=host_rstn&&!clear_host;
    wire cr_adc;
    capture_adc_reset u_capture_adc_reset (
        .clk_adc           (clk_adc   ),
        .base_rstn_adc     (rstn_adc  ),
        .clear_adc         (clear_adc ),
        .capture_rstn_adc  (cr_adc    )
    );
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
        .session_request(session_request),.session_payload(payload),.session_busy(session_busy),.session_response(reply),
        .capture_start(start_command), .capture_stop(stop_command),
        .window_samples(cfg_samples_host), .trigger_delay(cfg_delay_host),
        .capture_raw_adc(cfg_raw_adc_host),
        .capture_busy(busy_host||session_busy), .capture_ready(ready_host&&session_valid), .capture_empty(empty_host), .capture_status(status_host)
    );
    wire cfg_apply_ui,enable_adc,config_error_ui,config_busy_ui;
    wire [31:0] samples_ui,slot_bytes_ui,slot_count_ui,first_addr_ui,last_addr_ui;
    wire [31:0] samples_adc,delay_adc,slot_count_adc,produced_ui,consumed_ui;
    wire armed_ui,overrun_ui,ready_ui,idle_ui;
    wire fifo_overflow,sample_gap,capture_active,write_timeout,ring_full;
    wire [1:0] writer_state;
    wire ack_error,mailbox_read_timeout,mailbox_write_timeout;
    capture_window_config #(.DATA_BYTES(CAPACITY)) control (
        .host_clk(host_clk), .host_rstn(cr_host), .start_command(start_command), .stop_command(stop_command),
        .cfg_samples_host(cfg_samples_host), .cfg_delay_host(cfg_delay_host),
        .session_stopped(stopped),.session_delay(session_delay),.cfg_raw_adc_host(cfg_raw_adc_host), .raw_adc_ui(raw_adc_ui), .raw_adc_adc(raw_adc_adc),
        .busy_host(busy_host), .ready_host(ready_host), .empty_host(empty_host), .status_host(status_host),
        .ui_clk(ui_clk), .ui_rstn(cr_ui), .ready_ui(ready_ui), .idle_ui(idle_ui),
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
    window_capture_writer #(.STALL_CYCLES(10000)) dut (
        .produced_total(ptotal),.session_pause(session_pause),.cursor_idle(cursor_idle),
        .clk_adc(clk_adc), .rstn_adc(cr_adc), .enable(enable_adc), .sync_fpga(sync_fpga),
        .cfg_samples_adc(samples_adc), .cfg_delay_adc(delay_adc), .cfg_slot_count_adc(slot_count_adc),
        .valid(valid), .mag0(mag0), .ph0(ph0), .mag1(mag1), .ph1(ph1),
        .cfg_raw_adc_adc(raw_adc_adc), .raw_adc_valid(raw_adc_valid),
        .raw_adc_sample0(raw_adc_sample0), .raw_adc_sample1(raw_adc_sample1),
        .ui_clk(ui_clk), .ui_rstn(cr_ui), .consumed_blocks_ui(consumed_ui),
        .cfg_apply_ui(cfg_apply_ui), .cfg_samples_ui(samples_ui), .cfg_slot_bytes_ui(slot_bytes_ui),
        .cfg_first_addr_ui(first_addr_ui), .cfg_last_addr_ui(last_addr_ui),
        .fdma_waddr(data_waddr), .fdma_wsize(data_wsize), .fdma_wareq(data_wareq),
        .fdma_wdata(data_wdata), .fdma_wvalid(data_wvalid), .fdma_wbusy(data_wbusy), .fdma_wready(data_wready),
        .st_frame_wr_cnt(produced_ui), .st_fifo_overflow(fifo_overflow), .st_sample_gap(sample_gap),
        .st_capture_active(capture_active), .st_write_timeout(write_timeout), .st_ring_full(ring_full),
        .st_idle(idle_ui), .st_writer_state(writer_state), .st_armed(armed_ui), .st_trigger_overrun(overrun_ui)
    );
    capture_session_control #(.TIMEOUT_CYCLES(10000)) sessions (
        .host_clk(host_clk),.host_rstn(host_rstn),.request(session_request),.request_payload(payload),
        .busy(session_busy),.response(reply),.ui_clk(ui_clk),.ui_rstn(ui_rstn),.adc_clk(clk_adc),
        .stopped(stopped),.capture_idle(idle_ui),.cursor_idle(cursor_idle),.mailbox_idle(mailbox_idle),
        .ring_ready(ready_ui),.produced(ptotal),.flags({17'd0,raw_adc_ui,config_busy_ui,config_error_ui,overrun_ui,armed_ui,3'd0,ring_full,write_timeout,sample_gap,fifo_overflow,!idle_ui,capture_active,ready_ui}),
        .samples(samples_ui),.delay_cycles(session_delay),.stride(slot_bytes_ui),.slots(slot_count_ui),
        .consumed(ctotal),.valid_host(session_valid),.pause_ui(session_pause),.clear_ui(clear_ui),
        .clear_host(clear_host),.clear_adc(clear_adc)
    );
    wire [31:0] meta_waddr,fdma_raddr;
    wire [255:0] meta_wdata; wire meta_wareq,meta_wvalid,meta_wbusy,meta_wready;
    wire fdma_rareq,fdma_rready; wire [15:0] fdma_rsize;
    reg fdma_rbusy=0; reg [255:0] ack_memory=0,status_memory=0,read_snapshot=0;
    integer read_phase=0;
    wire fdma_rvalid=fdma_rbusy && read_phase==1;
    capture_ring_manager #(.SESSION_MODE(1),.WINDOW_MODE(1), .POLL_CYCLES(9), .TIMEOUT_CYCLES(300000)) manager (
        .session_consumed(ctotal[31:0]),.session_pause(session_pause),.mailbox_idle(mailbox_idle),
        .clk(ui_clk), .rstn(cr_ui), .produced_blocks(produced_ui), .capture_active(capture_active), .capture_idle(idle_ui),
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
                            if(status_memory[63:32] !== (status_memory[238] ? 32'd5 : 32'd6))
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


    task command;
        input [31:0] operation,token,ack,expected_result;
        begin
            wait(!session_busy);
            write_reg('h40,token,15,0,0);
            write_reg('h44,0,15,0,0);write_reg('h48,0,15,0,0);write_reg('h4c,0,15,0,0);
            write_reg('h50,ack,15,0,0);write_reg('h54,0,15,0,0);
            write_reg('h18,operation,15,0,0);
            wait(!session_busy);repeat(3) @(negedge host_clk);
            if(reply[127:96]!==expected_result) $fatal(1,"session result %d",reply[127:96]);
        end
    endtask
    initial begin
        #100;host_rstn=1;ui_rstn=1;rstn_adc=1;
        wait(ready_host);repeat(30) @(negedge host_clk);
        command(2,1,0,0);
        if(!session_valid) $fatal(1,"INIT did not validate session");
        start_run();pulse(1,10);wait(produced_ui==1);stop_run();
        command(2,2,0,1);
        if(ptotal!=1) $fatal(1,"INIT with unread data reset writer");
        command(3,1,1,0);wait(consumed_ui==1);wait(empty_host);
        command(2,2,0,0);
        expected_frames=0;transactions=0;commits=0;
        if(ptotal!=0||ctotal!=0||dut.started_blocks_adc!=0||dut.consumed_blocks_adc!=0)
            $fatal(1,"cross-domain session cursors did not reset");
        read_reg('h90,0,0);read_reg('h94,0,0);read_reg('ha0,2,0);
        write_reg('h08,16,15,0,0);write_reg('h14,1,15,0,0);raw_adc_valid=1;
        start_run();pulse(1,10);wait(produced_ui==1);stop_run();
        command(3,1,1,3);
        if(ctotal!=0) $fatal(1,"stale ACK freed new data");
        command(3,2,1,0);wait(empty_host);
        start_run();pulse(1,10);wait(produced_ui==2);stop_run();
        if(ptotal!=2) $fatal(1,"START must preserve session count");
        command(3,2,2,0);wait(empty_host);
        $display("PASS tb_session_window real XPM FIFO, INIT, unread protection, raw/polar, DDR addresses and stale ACK");
        $finish;
    end
    initial begin #2000000; $fatal(1,"session window timeout"); end
endmodule
