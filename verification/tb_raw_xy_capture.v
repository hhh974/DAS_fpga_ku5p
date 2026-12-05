`timescale 1ns / 1ps
// 使用真实 XPM CDC 和 FIFO 仿真网表；仅 DDR/FDMA 对端为可控行为模型。
// 黄金样点由原始外部脉冲时刻和采样周期计算，不使用 DUT 的窗口计数器生成。
module tb_raw_xy_capture;
    localparam [31:0] BASE = 32'h00100000;
    localparam [31:0] CAPACITY = 32'd3014400; // 最大幅相三槽、最大原始一槽，验证余量和回卷
    reg host_clk=0, ui_clk=0, clk_adc=0;
    always #2.501 host_clk=~host_clk;
    always #1.501 ui_clk=~ui_clk;
    always #2 clk_adc=~clk_adc;
    reg host_rstn=0, ui_rstn=0, rstn_adc=0;
    reg sync_fpga=0, valid=1;
    reg raw_adc_valid=1;
    reg [7:0] source_error=0;
    reg injected_write_error=0; // 模拟数据事务中途返回的一拍错误指示
    wire [31:0] cfg_mode_host,mode_ui;
    wire [1:0] mode_adc;
    wire [9:0] highwater;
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
        .capture_raw_adc(cfg_raw_adc_host), .capture_data_mode(cfg_mode_host),
        .capture_busy(busy_host), .capture_ready(ready_host), .capture_empty(empty_host), .capture_status(status_host)
    );
    wire cfg_apply_ui,enable_adc,config_error_ui,config_busy_ui;
    wire [31:0] samples_ui,slot_bytes_ui,slot_count_ui,first_addr_ui,last_addr_ui;
    wire [31:0] samples_adc,delay_adc,slot_count_adc,produced_ui,consumed_ui;
    wire armed_ui,overrun_ui,ready_ui,idle_ui;
    wire fifo_overflow,sample_gap,capture_active,write_timeout,ring_full,write_error;
    wire [1:0] writer_state;
    wire ack_error,mailbox_read_timeout,mailbox_write_timeout;
    capture_window_config #(.DATA_BYTES(CAPACITY), .EXTENDED_CONFIG(1)) control (
        .host_clk(host_clk), .host_rstn(host_rstn), .start_command(start_command), .stop_command(stop_command),
        .cfg_samples_host(cfg_samples_host), .cfg_delay_host(cfg_delay_host),
        .cfg_mode_host(cfg_mode_host), .mode_ui(mode_ui), .mode_adc(mode_adc),
        .produced_total_ui({32'd0,produced_ui}), .consumed_total_ui({32'd0,consumed_ui}),
        .cfg_raw_adc_host(cfg_raw_adc_host), .raw_adc_ui(raw_adc_ui), .raw_adc_adc(raw_adc_adc),
        .busy_host(busy_host), .ready_host(ready_host), .empty_host(empty_host), .status_host(status_host),
        .ui_clk(ui_clk), .ui_rstn(ui_rstn), .ready_ui(ready_ui), .idle_ui(idle_ui),
        .produced_ui(produced_ui), .consumed_ui(consumed_ui),
        .fault_status_ui({write_error,mailbox_write_timeout,mailbox_read_timeout,ack_error,ring_full,write_timeout,sample_gap,fifo_overflow}),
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
        .cfg_raw_xy_adc(mode_adc==2), .raw_adc_y_sample0(~raw_adc_sample0), .raw_adc_y_sample1(~raw_adc_sample1),
        .raw_adc_error(source_error), .fdma_werror(injected_write_error), .st_fifo_highwater(highwater),
        .st_write_error(write_error),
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
        .raw_xy_mode(mode_ui==2), .write_error(write_error),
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
    integer data_beats=0,zero_fill_beats=0; // 从外部实际握手统计写事务完整性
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
                    if(current_addr>=BASE) begin
                        data_beats=data_beats+1;
                        if(fdma_wdata===256'd0) zero_fill_beats=zero_fill_beats+1;
                    end
                    if(current_addr>=BASE && check_data) begin
                        expected_beat=0;
                        if(expected_raw[transactions]) begin
                            for(j=0;j<8;j=j+1) begin
                                expected_raw_code=expected_cycle[transactions]*2+word_index*8+j;
                                expected_beat[j*32+:16]={{2{expected_raw_code[13]}},expected_raw_code};
                                expected_beat[j*32+16+:16]=~{{2{expected_raw_code[13]}},expected_raw_code};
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
                            if(status_memory[63:32] !== (status_memory[238] ? 32'd7 : 32'd6))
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
                expected_stride[expected_frames]=cfg_raw_adc_host ? cfg_samples_host*4 : ((cfg_samples_host+31)/32)*32;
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
            expected_bytes=cfg_raw_adc_host ? cfg_samples_host*4 : ((cfg_samples_host+31)/32)*32;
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

    integer test_length;
    integer index;
    integer fault_mode;
    integer saved_frames;
    reg [31:0] test_mode[0:0];
    initial begin
        $readmemh("raw_xy_test_mode.mem",test_mode);
        fault_mode=test_mode[0];
        $display("RUN raw XY mode=%0d",fault_mode);
        repeat(40) @(negedge clk_adc);rstn_adc=1;ui_rstn=1;host_rstn=1;
        wait(ready_host&&empty_host);
        repeat(40) @(negedge clk_adc);
        if(highwater!=0) $fatal(1,"Reset full protection polluted FIFO highwater");
        write_reg(20,2,15,0,0);
        read_reg(20,2,0);read_reg('h28,3,0);read_reg('h2c,28,0);read_reg('h30,7,0);
        write_reg(20,32'h10000002,15,0,2);read_reg(20,2,0);
        if(fault_mode!=0) begin
            check_data=0;
            if(fault_mode==1 || fault_mode==2 || fault_mode==5) write_reg(8,8,15,0,0);
            else if(fault_mode==4) write_reg(8,251200,15,0,0);
            if(fault_mode==4) inject_stall=1;
            start_run();
            // 首周期错误在触发前置位；末周期按外部脉冲计算，不读DUT索引。
            if(fault_mode==1) source_error=8'h01;
            if(fault_mode==5) source_error=8'h80;
            if(fault_mode==2) begin
                @(negedge clk_adc); sync_fpga=1;
                // 检测沿为第三个后续posedge；N=8最后源周期为第七个。
                repeat(2) @(negedge clk_adc);sync_fpga=0;
                repeat(4) @(negedge clk_adc);source_error=8'h10;
                @(negedge clk_adc);source_error=0;
                wait(sample_gap);
            end else pulse(1,2);
            if(fault_mode==3) begin
                raw_adc_valid=0; // 已接单且后续永不供数，必须补零到本帧长度
                wait(sample_gap);
            end
            if(fault_mode==4) begin wait(fifo_overflow);inject_stall=0;end
            if(fault_mode==1 || fault_mode==5) wait(sample_gap);
            if(fault_mode==6) begin
                wait(fdma_wbusy && current_addr>=BASE && word_index>=140);
                @(negedge ui_clk); injected_write_error=1;
                @(negedge ui_clk); injected_write_error=0;
                wait(write_error);
                repeat(8) @(negedge clk_adc);
                if(capture_active) $fatal(1,"Write error did not stop ADC while input remained valid");
            end
            stop_run();
            if(produced_ui!=0 || write_timeout) $fatal(1,"Fault published or did not drain");
            if(fault_mode==6 && (data_beats!=625 || transactions!=1 || zero_fill_beats==0 || sample_gap || fifo_overflow))
                $fatal(1,"Write error drain contract beats=%0d transactions=%0d zero=%0d",data_beats,transactions,zero_fill_beats);
            repeat(80) @(negedge clk_adc);
            if(fault_mode==4 && highwater!=512) $fatal(1,"Full FIFO highwater did not reach 512");
            $display("PASS raw XY fault=%0d drain, P unchanged, highwater=%0d",fault_mode,highwater);
            $finish;
        end
        for(index=0;index<6;index=index+1) begin
            case(index)
                0:test_length=8;1:test_length=16;2:test_length=24;
                3:test_length=5000;4:test_length=50000;default:test_length=251200;
            endcase
            write_reg(8,test_length,15,0,0);
            start_run();pulse(1,2);stop_run();
            wait(produced_ui==expected_frames);
            write_reg(12,250,15,0,2); // 有未读帧时只改D也必须拒绝
            read_reg(12,0,0);
            ack_all();
        end
        // 三槽环的准入：满环时触发被拒绝，延迟到期前ACK也不补采。
        write_reg(12,250,15,0,0);start_run();
        pulse(1,2);wait(produced_ui==expected_frames);
        pulse(1,2);wait(produced_ui==expected_frames);
        pulse(1,2);wait(produced_ui==expected_frames);
        saved_frames=produced_ui;
        pulse(0,2);wait(ring_full);
        @(negedge ui_clk);ack_memory={160'd0,produced_ui,32'd1,32'h314b4341};
        repeat(280) @(negedge clk_adc);
        if(produced_ui!=saved_frames) $fatal(1,"Full-at-edge trigger revived after ACK");
        stop_run();ack_all();
        // 已通过准入的延迟被STOP取消，不能增加预留计数。
        start_run();pulse(0,2);stop_run();
        if(produced_ui!=saved_frames) $fatal(1,"STOP during delay created frame");
        if(highwater==0 || fifo_overflow || sample_gap || write_timeout) $fatal(1,"Normal FIFO telemetry or fault");
        $display("PASS raw XY all lengths, signed interleave, DDR wrap, delay guard, full-at-edge, highwater=%0d",highwater);
        $finish;
    end
    initial begin #20000000;$fatal(1,"raw XY test timeout");end
endmodule
