`timescale 1ns/1ps
module tb_continuous_ring;
 localparam BEATS=4,SLOTS=3,STRIDE=128,BASE=32'h00100000;
 localparam ACK_MAGIC=32'h314b4341,STATUS_MAGIC=32'h31504143;
 reg clk_adc=0,ui_clk=0,host_clk=0;
 always #2 clk_adc=~clk_adc;
 always #1.571 ui_clk=~ui_clk;
 always #2.503 host_clk=~host_clk;
 reg rstn_adc=0,ui_rstn=0,host_rstn=0,valid=1;
 reg start_command=0,stop_command=0;
 reg [15:0] command_sequence_host=0;
 wire [15:0] command_sequence_ui;
 always @(posedge host_clk)
   if (!host_rstn) command_sequence_host<=0;
   else if (start_command || stop_command) command_sequence_host<=command_sequence_host+1'b1;
 xpm_cdc_gray #(.WIDTH(16),.DEST_SYNC_FF(2),.REG_OUTPUT(1),.INIT_SYNC_FF(1)) command_cdc(
   .src_clk(host_clk),.src_in_bin(command_sequence_host),.dest_clk(ui_clk),.dest_out_bin(command_sequence_ui));
 wire run_request,run_adc,ready_adc,enable;
 wire manager_ready,ack_error,read_timeout,write_timeout;
 reg [15:0] mag0=0,mag1=1,ph0=0,ph1=0;
 wire [31:0] consumed_blocks,st_frame_wr_cnt;
 wire st_fifo_overflow,st_sample_gap,st_capture_active,st_write_timeout,st_ring_full,st_idle;
 wire [1:0] st_writer_state;
 wire [31:0] data_waddr;wire [15:0] data_wsize;wire data_wareq,data_wvalid,data_wbusy,data_wready;wire[255:0] data_wdata;
 continuous_capture_writer #(.FRAME_BEATS(BEATS),.SLOT_BYTES(STRIDE),.N_FRAMES(SLOTS),.FRAME_BASE(BASE),.STALL_CYCLES(1000)) dut(
   .clk_adc(clk_adc),.rstn_adc(rstn_adc),.enable(enable),.valid(valid),.mag0(mag0),.ph0(ph0),.mag1(mag1),.ph1(ph1),
   .ui_clk(ui_clk),.ui_rstn(ui_rstn),.consumed_blocks_ui(consumed_blocks),
   .fdma_waddr(data_waddr),.fdma_wsize(data_wsize),.fdma_wareq(data_wareq),.fdma_wdata(data_wdata),.fdma_wvalid(data_wvalid),.fdma_wbusy(data_wbusy),.fdma_wready(data_wready),
   .st_frame_wr_cnt(st_frame_wr_cnt),.st_fifo_overflow(st_fifo_overflow),.st_sample_gap(st_sample_gap),.st_capture_active(st_capture_active),
   .st_write_timeout(st_write_timeout),.st_ring_full(st_ring_full),.st_idle(st_idle),.st_writer_state(st_writer_state));
 capture_run_control control(.host_clk(host_clk),.host_rstn(host_rstn),.start_command(start_command),.stop_command(stop_command),.ui_clk(ui_clk),.idle_ui(st_idle),.run_request(run_request));
 xpm_cdc_single #(.DEST_SYNC_FF(2),.INIT_SYNC_FF(1),.SRC_INPUT_REG(0)) run_cdc(.src_clk(host_clk),.src_in(run_request),.dest_clk(clk_adc),.dest_out(run_adc));
 xpm_cdc_single #(.DEST_SYNC_FF(2),.INIT_SYNC_FF(1),.SRC_INPUT_REG(0)) ready_cdc(.src_clk(ui_clk),.src_in(manager_ready),.dest_clk(clk_adc),.dest_out(ready_adc));
 assign enable=run_adc&&ready_adc;
 wire [31:0] meta_waddr,fdma_raddr;
 wire meta_wareq,meta_wvalid,meta_wbusy,meta_wready;wire[255:0] meta_wdata;
 wire fdma_rareq,fdma_rready;wire[15:0]fdma_rsize;reg fdma_rbusy=0;wire[255:0]fdma_rdata;wire fdma_rvalid;
 capture_ring_manager #(.BLOCK_BYTES(STRIDE),.BLOCK_COUNT(SLOTS),.POLL_CYCLES(3),.TIMEOUT_CYCLES(1000)) mgr(
   .clk(ui_clk),.rstn(ui_rstn),.produced_blocks(st_frame_wr_cnt),.capture_active(st_capture_active),.capture_idle(st_idle),
   .command_sequence(command_sequence_ui),.capture_faults({st_ring_full,st_write_timeout,st_sample_gap,st_fifo_overflow}),.consumed_blocks(consumed_blocks),.ready(manager_ready),.ack_error(ack_error),.read_timeout(read_timeout),.write_timeout(write_timeout),
   .meta_waddr(meta_waddr),.meta_wareq(meta_wareq),.meta_wdata(meta_wdata),.meta_wvalid(meta_wvalid),.meta_wbusy(meta_wbusy),.meta_wready(meta_wready),
   .fdma_raddr(fdma_raddr),.fdma_rareq(fdma_rareq),.fdma_rsize(fdma_rsize),.fdma_rready(fdma_rready),.fdma_rbusy(fdma_rbusy),.fdma_rdata(fdma_rdata),.fdma_rvalid(fdma_rvalid));
 wire[31:0]fdma_waddr;wire[15:0]fdma_wsize;wire fdma_wareq,fdma_wvalid,fdma_wready;wire[255:0]fdma_wdata;reg fdma_wbusy=0;
 fdma_write_arbiter arb(.clk(ui_clk),.rstn(ui_rstn),.data_waddr(data_waddr),.data_wsize(data_wsize),.data_wareq(data_wareq),.data_wdata(data_wdata),.data_wvalid(data_wvalid),.data_wbusy(data_wbusy),.data_wready(data_wready),
 .meta_waddr(meta_waddr),.meta_wareq(meta_wareq),.meta_wdata(meta_wdata),.meta_wvalid(meta_wvalid),.meta_wbusy(meta_wbusy),.meta_wready(meta_wready),
 .fdma_waddr(fdma_waddr),.fdma_wsize(fdma_wsize),.fdma_wareq(fdma_wareq),.fdma_wdata(fdma_wdata),.fdma_wvalid(fdma_wvalid),.fdma_wbusy(fdma_wbusy),.fdma_wready(fdma_wready));
 integer src=0,windows=0,pairs=0,pushed=0,popped=0,transactions=0,commits=0,meta_writes=0,reads=0,simultaneous=0;
 integer host_consumed=0,in_tx=0,write_phase=0,read_phase=0,slot,j,last_pair_time=0;
 reg checking_continuity=0;
 reg[255:0]expected[0:255],build_beat,pending_data[0:3],memory[0:11];
 integer slot_generation[0:2];
 reg[255:0]ack_memory=0,status_memory=0,read_snapshot=0;
 reg[31:0]write_addr=0;reg[15:0]write_size=0;
 assign fdma_wready=fdma_wbusy&&write_phase==1;
 assign fdma_rvalid=fdma_rbusy&&read_phase==1;
 assign fdma_rdata=read_snapshot;
 always @(negedge clk_adc) begin
  src=src+1;mag0=src*2;mag1=src*2+1;ph0=16'hc000^mag0;ph1=16'h4000^mag1;
 end
 always @(posedge clk_adc) if(rstn_adc) begin
  if(dut.take_sample_pair_adc) begin
   if(checking_continuity&&$time-last_pair_time!=4) $fatal(1,"Continuous source gap");
   checking_continuity=1;last_pair_time=$time;
   if(dut.pair_index_adc==0) begin windows=windows+1;if(dut.reserved_blocks_adc>SLOTS)$fatal(1,"Over-reserved ring");end
   if(dut.pair_index_adc[1:0]==0)build_beat=0;
   build_beat[dut.pair_index_adc[1:0]*64+:64]={ph1,mag1,ph0,mag0};pairs=pairs+1;
   if(dut.pair_index_adc[1:0]==3)begin expected[pushed]=build_beat;pushed=pushed+1;end
  end else if(!dut.capture_running_adc)checking_continuity=0;
 end
 always @(posedge ui_clk) if(ui_rstn) begin
  if(st_fifo_overflow||st_sample_gap||st_write_timeout||ack_error||read_timeout||write_timeout)$fatal(1,"Unexpected capture/mailbox fault");
  if(st_frame_wr_cnt>commits)$fatal(1,"Data published before DDR commit");
  if(fdma_wbusy&&fdma_rbusy)simultaneous=simultaneous+1;
  case(write_phase)
   0:if(fdma_wareq)begin
    write_addr=fdma_waddr;write_size=fdma_wsize;in_tx=0;
    if(write_addr==0||write_addr==32'h20)begin if(write_size!=1)$fatal(1,"Metadata size");end
    else begin
     if(write_size!=BEATS||write_addr!==BASE+(transactions%SLOTS)*STRIDE)$fatal(1,"Data slot/length");
     if(transactions-host_consumed>=SLOTS)$fatal(1,"Overwrite unread slot");
     transactions=transactions+1;
    end
    fdma_wbusy<=1;write_phase=1;
   end
   1:if(fdma_wvalid&&fdma_wready)begin
    if(fdma_waddr!==write_addr||fdma_wsize!==write_size)$fatal(1,"Owner/geometry changed");
    pending_data[in_tx]=fdma_wdata;
    if(write_addr>=BASE)begin
     if(popped>=pushed||fdma_wdata!==expected[popped])$fatal(1,"Data/golden mismatch at beat %d",popped);
     popped=popped+1;
    end
    in_tx=in_tx+1;if(in_tx==write_size)write_phase=2;
   end
   2:begin
    if(write_addr==0)begin
     if(meta_writes!=0)$fatal(1,"ACK mailbox unexpectedly rewritten");
     ack_memory=pending_data[0];meta_writes=meta_writes+1;
    end else if(write_addr==32'h20)begin
     if(pending_data[0][31:0]!==STATUS_MAGIC||pending_data[0][63:32]!==1||pending_data[0][95:64]!==BASE||pending_data[0][127:96]!==STRIDE||pending_data[0][159:128]!==SLOTS)
       $fatal(1,"Status layout/geometry");
     if(pending_data[0][191:160]>commits||pending_data[0][223:192]>pending_data[0][191:160])$fatal(1,"Incoherent published cursors");
     status_memory=pending_data[0];meta_writes=meta_writes+1;
    end else begin
     slot=(write_addr-BASE)/STRIDE;
     for(j=0;j<BEATS;j=j+1)memory[slot*BEATS+j]=pending_data[j];
     slot_generation[slot]=commits;commits=commits+1;
    end
    fdma_wbusy<=0;write_phase=0;
   end
  endcase
  case(read_phase)
   0:if(fdma_rareq)begin
    if(fdma_raddr!=0||fdma_rsize!=1)$fatal(1,"ACK read geometry");
    read_snapshot=ack_memory;fdma_rbusy<=1;read_phase=1;
   end
   1:if(fdma_rvalid&&fdma_rready)read_phase=2;
   2:begin fdma_rbusy<=0;read_phase=0;reads=reads+1;end
  endcase
 end
 task host_start;begin @(negedge host_clk);start_command=1;@(negedge host_clk);start_command=0;end endtask
 task host_stop;begin @(negedge host_clk);stop_command=1;@(negedge host_clk);stop_command=0;end endtask
 reg[255:0]expected_status;
 initial begin
  for(j=0;j<SLOTS;j=j+1)slot_generation[j]=-1;
  repeat(10)@(negedge clk_adc);rstn_adc=1;
  @(negedge ui_clk);ui_rstn=1;@(negedge host_clk);host_rstn=1;
  wait(manager_ready&&st_idle&&status_memory[31:0]==STATUS_MAGIC);
  repeat(15)@(negedge host_clk);
  if(windows||transactions||run_request)$fatal(1,"Unexpected autostart");
  if(ack_memory!=={160'd0,32'd0,32'd1,ACK_MAGIC})$fatal(1,"ACK init packet");
  host_start();wait(windows==2);host_stop();
  wait(st_idle&&st_frame_wr_cnt==2);repeat(20)@(negedge host_clk);
  if(windows!=2||commits!=2||st_ring_full)$fatal(1,"Initial two-block STOP/drain failed");
  for(j=0;j<2*BEATS;j=j+1)if(memory[j]!==expected[j])$fatal(1,"Host C2H data mismatch before ACK");
  // Host has read both committed slots; H2C publishes one aligned ACK packet.
  @(negedge ui_clk);host_consumed=2;ack_memory={160'd0,32'd2,32'd1,ACK_MAGIC};
  wait(consumed_blocks==2&&dut.consumed_blocks_adc==2);
  $display("PASS: actual manager initialized ACK/status; host C2H verified two blocks then H2C ACK jumped0->2 through real AMD handshake");
  host_start();wait(st_ring_full);wait(st_idle&&st_frame_wr_cnt==5);
  repeat(80)@(negedge ui_clk);
  if(windows!=5||transactions!=5||commits!=5||pairs!=5*BEATS*4||popped!=20||consumed_blocks!=2)$fatal(1,"Final full-ring counts");
  if(slot_generation[0]!=3||slot_generation[1]!=4||slot_generation[2]!=2)$fatal(1,"Wrong wrapped slot ownership");
  for(j=0;j<BEATS;j=j+1)begin
   if(memory[j]!==expected[3*BEATS+j]||memory[BEATS+j]!==expected[4*BEATS+j]||memory[2*BEATS+j]!==expected[2*BEATS+j])$fatal(1,"Unread slots not preserved");
  end
  expected_status={32'h00030041,32'd2,32'd5,32'd3,32'd128,BASE,32'd1,STATUS_MAGIC};
  if(status_memory!==expected_status)$fatal(1,"Final status mismatch %h expected %h",status_memory,expected_status);
  if(simultaneous==0||reads<2)$fatal(1,"No simultaneous FDMA read/write coverage");
  // All three unread blocks have now been verified above; host releases them.
  @(negedge ui_clk);host_consumed=5;ack_memory={160'd0,32'd5,32'd1,ACK_MAGIC};
  wait(consumed_blocks==5&&dut.consumed_blocks_adc==5);
  repeat(60)@(negedge ui_clk);
  if(commits!=5||windows!=5||!st_ring_full||!st_idle)$fatal(1,"ACK alone restarted full capture");
  host_stop();repeat(40)@(negedge host_clk);
  if(commits!=5||st_frame_wr_cnt!=5||!st_ring_full||!st_idle)$fatal(1,"Stopped full ring changed data");
  host_start();wait(windows==6);host_stop();
  wait(st_idle&&st_frame_wr_cnt==6);repeat(80)@(negedge ui_clk);
  if(st_ring_full||windows!=6||transactions!=6||commits!=6||popped!=24||data_waddr!==BASE)
    $fatal(1,"STOP->START full-ring recovery lost counters/slots");
  for(j=0;j<BEATS;j=j+1)if(memory[2*BEATS+j]!==expected[5*BEATS+j])$fatal(1,"Recovered block data mismatch");
  expected_status={32'h00060001,32'd5,32'd6,32'd3,32'd128,BASE,32'd1,STATUS_MAGIC};
  if(status_memory!==expected_status)$fatal(1,"Recovery status mismatch %h expected %h",status_memory,expected_status);
  $display("PASS: wrapped only acknowledged slots; stalled host fills3 slots, last block commits, ACK alone cannot restart");
  $display("PASS: explicit STOP->START after credits return recovers full ring; produced6 consumed5 flags0x00060001; counters/slots preserved");
  $display("PASS: coherent metadata and simultaneous read/write cycles=%0d",simultaneous);
  $display("PASS: integrated continuous writer + ring manager + write arbiter + run control + real AMD XPM CDC");
  $finish;
 end
 initial begin #100000;$fatal(1,"Integrated ring watchdog");end
endmodule
