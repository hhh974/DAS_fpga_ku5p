`timescale 1ns/1ps

// Small behavioral FWFT FIFO. The common module name replaces the generated
// FIFO model in this test only. Gray pointers model visibility latency.
module fifo_256x512 (
    input  wire         rst,
    input  wire         wr_clk,
    input  wire         wr_en,
    input  wire [255:0] din,
    output wire         full,
    output wire         wr_rst_busy,
    input  wire         rd_clk,
    input  wire         rd_en,
    output wire [255:0] dout,
    output wire         empty,
    output wire         rd_rst_busy
);
    reg [255:0] mem [0:3];
    reg [2:0] wr_ptr, rd_ptr;
    reg [2:0] wr_gray, rd_gray;
    reg [2:0] wr_gray_meta, wr_gray_rd, rd_gray_meta, rd_gray_wr;
    reg [1:0] wr_reset, rd_reset;
    wire [2:0] next_wr = wr_ptr + 3'd1;
    wire [2:0] next_rd = rd_ptr + 3'd1;

    assign full = wr_gray == {~rd_gray_wr[2:1], rd_gray_wr[0]};
    assign empty = rd_gray == wr_gray_rd;
    assign dout = mem[rd_ptr[1:0]];
    assign wr_rst_busy = |wr_reset;
    assign rd_rst_busy = |rd_reset;

    always @(posedge wr_clk) begin
        if (rst) begin
            wr_ptr <= 0;
            wr_gray <= 0;
            rd_gray_meta <= 0;
            rd_gray_wr <= 0;
            wr_reset <= 2'b11;
        end else begin
            wr_reset <= {wr_reset[0], 1'b0};
            rd_gray_meta <= rd_gray;
            rd_gray_wr <= rd_gray_meta;
            if (wr_en) begin
                if (full || wr_rst_busy)
                    $fatal(1, "Write issued while behavioral FIFO is unavailable");
                mem[wr_ptr[1:0]] <= din;
                wr_ptr <= next_wr;
                wr_gray <= next_wr ^ (next_wr >> 1);
            end
        end
    end

    always @(posedge rd_clk) begin
        if (rst) begin
            rd_ptr <= 0;
            rd_gray <= 0;
            wr_gray_meta <= 0;
            wr_gray_rd <= 0;
            rd_reset <= 2'b11;
        end else begin
            rd_reset <= {rd_reset[0], 1'b0};
            wr_gray_meta <= wr_gray;
            wr_gray_rd <= wr_gray_meta;
            if (rd_en) begin
                if (empty || rd_rst_busy)
                    $fatal(1, "Read issued while behavioral FIFO is unavailable");
                rd_ptr <= next_rd;
                rd_gray <= next_rd ^ (next_rd >> 1);
            end
        end
    end
endmodule



// Behavioral four-phase CDC model. Exercises stable payload and non-unit jumps;
// it does not model analog metastability or replace implementation CDC analysis.
module xpm_cdc_handshake #(parameter DEST_EXT_HSK=0,DEST_SYNC_FF=2,SRC_SYNC_FF=2,WIDTH=32)(
 input src_clk,input [WIDTH-1:0] src_in,input src_send,output wire src_rcv,
 input dest_clk,output reg [WIDTH-1:0] dest_out=0,output reg dest_req=0,input dest_ack);
 reg [1:0] req_pipe=0,ack_pipe=0;
 reg received=0;
 assign src_rcv=ack_pipe[1];
 always @(posedge src_clk) ack_pipe<={ack_pipe[0],received};
 always @(posedge dest_clk) begin
  req_pipe<={req_pipe[0],src_send}; dest_req<=0;
  if(req_pipe[1] && !received) begin
    dest_out<=src_in; dest_req<=1; received<=1;
  end else if(!req_pipe[1]) received<=0;
 end
endmodule

module tb_continuous;
 localparam BEATS=16, PAIRS=BEATS*4, SLOTS=3, STRIDE=BEATS*32;
 localparam BASE=32'h00100000;
 reg clk_adc=0,ui_clk=0;
 always #2 clk_adc=~clk_adc;
 always #1.571 ui_clk=~ui_clk;
 reg rstn_adc=0,ui_rstn=0,enable=0,valid=1;
 reg [31:0] consumed_blocks_ui=0;
 reg [15:0] mag0=0,mag1=1,ph0=0,ph1=0;
 wire [31:0] fdma_waddr,st_frame_wr_cnt;
 wire fdma_wareq,fdma_wvalid,fdma_wready;
 wire [15:0] fdma_wsize;
 wire [255:0] fdma_wdata;
 reg fdma_wbusy=0;
 wire st_fifo_overflow,st_sample_gap,st_capture_active,st_write_timeout,st_ring_full,st_idle;
 wire [1:0] st_writer_state;
 continuous_capture_writer #(.FRAME_BEATS(BEATS),.SLOT_BYTES(STRIDE),.N_FRAMES(SLOTS),
   .FRAME_BASE(BASE),.STALL_CYCLES(400)) dut(.*);
 integer src=0,windows=0,pairs=0,pushed=0,popped=0,transactions=0,responses=0;
 integer in_tx=0,delay_response=0;
 integer last_pair_time=0;
 reg checking_continuity=0;
 reg [255:0] build_beat;
 reg [255:0] expected_data[0:1023];
 reg block_response=0,expect_fault=0;
 reg [31:0] prior_addr;
 reg [15:0] prior_size;
 reg held=0;
 assign fdma_wready=fdma_wbusy && in_tx<BEATS;
 always @(negedge clk_adc) begin
   src=src+1; mag0=src*2;mag1=src*2+1;ph0=16'hc000^mag0;ph1=16'h4000^mag1;
 end
 always @(posedge clk_adc) begin
  if(!rstn_adc) begin
    windows=0;pairs=0;pushed=0;last_pair_time=0;checking_continuity=0;
  end else if(dut.take_sample_pair_adc) begin
    if(checking_continuity && $time-last_pair_time!=4)
      $fatal(1,"Gap in active continuous capture including block boundary");
    checking_continuity=1;last_pair_time=$time;
    if(dut.pair_index_adc==0) begin
      windows=windows+1;
      if(dut.reserved_blocks_adc>SLOTS) $fatal(1,"Producer reserved unread slot");
    end
    if(dut.pair_index_adc[1:0]==0) build_beat=0;
    build_beat[dut.pair_index_adc[1:0]*64+:64]={ph1,mag1,ph0,mag0};
    pairs=pairs+1;
    if(dut.pair_index_adc[1:0]==3) begin expected_data[pushed]=build_beat;pushed=pushed+1;end
  end else if(!dut.capture_running_adc) checking_continuity=0;
 end
 always @(posedge ui_clk) begin
  if(!ui_rstn) begin
    fdma_wbusy<=0;transactions=0;responses=0;in_tx=0;delay_response=0;popped=0;held=0;
  end else begin
    if(st_fifo_overflow || st_write_timeout || (st_sample_gap&&!expect_fault)) $fatal(1,"Unexpected source fault");
    if(st_frame_wr_cnt>responses) $fatal(1,"Published before response");
    if(held && (fdma_waddr!==prior_addr || fdma_wsize!==prior_size)) $fatal(1,"Changed request while busy");
    held=fdma_wareq || fdma_wbusy;prior_addr=fdma_waddr;prior_size=fdma_wsize;
    if(!fdma_wbusy && fdma_wareq) begin
      if(fdma_wsize!=BEATS || fdma_waddr!==BASE+(transactions%SLOTS)*STRIDE) $fatal(1,"Wrong fixed slot geometry");
      if(transactions-consumed_blocks_ui>=SLOTS) $fatal(1,"Overwrote unread block");
      transactions=transactions+1;in_tx=0;fdma_wbusy<=1;
    end
    if(fdma_wvalid&&fdma_wready) begin
      if(popped<pushed) begin
       if(fdma_wdata!==expected_data[popped]) $fatal(1,"Sample order/data wrong at beat %0d",popped);
       popped=popped+1;
      end else if(!expect_fault || fdma_wdata!==0) $fatal(1,"Unexpected zero fill/missing source beat");
      in_tx=in_tx+1;delay_response=4;
    end
    if(fdma_wbusy&&in_tx==BEATS&&!block_response) begin
      if(delay_response==0) begin fdma_wbusy<=0;responses=responses+1;end
      else delay_response=delay_response-1;
    end
  end
 end
 task reset_all;
  begin
   @(negedge clk_adc);enable=0;valid=1;rstn_adc=0;
   @(negedge ui_clk);ui_rstn=0;consumed_blocks_ui=0;block_response=0;
   repeat(30) @(negedge clk_adc);
   rstn_adc=1;@(negedge ui_clk);ui_rstn=1;
   wait(st_idle);
  end
 endtask
 task start;
  begin @(negedge clk_adc);enable=1;wait(st_capture_active);end
 endtask
 task stop;
  begin @(negedge clk_adc);enable=0;end
 endtask
 task check_stopped(input integer frames);
  begin
   wait(st_idle);repeat(20) @(negedge clk_adc);
   if(windows!=frames || st_frame_wr_cnt!=frames || transactions!=frames || responses!=frames || pairs!=frames*PAIRS || pushed!=frames*BEATS || popped!=pushed)
    $fatal(1,"Incorrect complete-block stop: windows=%d count=%d pairs=%d beats=%d",windows,st_frame_wr_cnt,pairs,popped);
  end
 endtask
 initial begin
  reset_all();repeat(100) @(negedge clk_adc);
  if(windows || transactions || st_capture_active) $fatal(1,"Autostart without enable");
  start();wait(windows==2);wait(dut.pair_index_adc==7);stop();check_stopped(2);
  $display("PASS: no autostart; no gaps across blocks; midblock STOP finishes real-data block then drains");

  @(negedge ui_clk);consumed_blocks_ui=2;
  wait(dut.consumed_blocks_adc==2);
  if(st_ring_full) $fatal(1,"Premature full");
  block_response=1;start();wait(windows==3);wait(dut.pair_index_adc==7);stop();
  wait(!st_capture_active && st_writer_state==3);
  repeat(20) @(negedge ui_clk);
  if(st_idle || st_frame_wr_cnt!=2) $fatal(1,"Premature idle/commit under response stall");
  block_response=0;check_stopped(3);
  start();wait(windows==4);wait(dut.pair_index_adc==7);stop();check_stopped(4);
  $display("PASS: consumed cursor jumped 0->2 via handshake; two restarts keep cumulative count and ring slot order");

  @(negedge ui_clk);consumed_blocks_ui=4;
  wait(dut.consumed_blocks_adc==4);
  start();wait(st_ring_full);wait(st_idle);
  // ACK alone does not resume the source while the original enable remains high.
  check_stopped(7);
  @(negedge ui_clk);consumed_blocks_ui=7;
  wait(dut.consumed_blocks_adc==7);
  repeat(200) @(negedge clk_adc);
  if(st_frame_wr_cnt!=7 || windows!=7 || transactions!=7 || !st_ring_full || !st_idle)
    $fatal(1,"Ring full overwrote unread data or ACK alone restarted capture");
  stop();wait(st_idle);
  start();wait(windows==8);wait(dut.pair_index_adc==7);stop();check_stopped(8);
  if(st_ring_full || fdma_waddr!==BASE+2*STRIDE || dut.started_blocks_adc!=8)
    $fatal(1,"Explicit STOP->START did not recover full ring preserving count/slot");
  $display("PASS: full preserves unread data; ACK alone cannot restart; explicit STOP->START resumes one valid block without resetting count/slots");

  reset_all();expect_fault=1;start();
  wait(dut.pair_index_adc==8);@(negedge clk_adc);valid=0;enable=0;
  wait(st_sample_gap);@(negedge clk_adc);valid=1;
  wait(responses==1);repeat(20) @(negedge ui_clk);
  if(st_frame_wr_cnt!=0 || transactions!=1 || in_tx!=BEATS || !st_sample_gap)
    $fatal(1,"Faulted partial block incorrectly published or not closed");
  @(negedge clk_adc);enable=1;
  repeat(80) @(negedge clk_adc);
  if(st_capture_active || st_frame_wr_cnt!=0 || transactions!=1 || !st_sample_gap)
    $fatal(1,"START improperly cleared hard sample-gap fault");
  $display("PASS: input gap closes unpublished partial block; START cannot clear sticky hard fault");
  $display("PASS: continuous capture / stop-restart / jumping credits / ring full / source fault; ADC4ns UI3.142ns");
  $finish;
 end
 initial begin #30000;$fatal(1,"Watchdog");end
endmodule
