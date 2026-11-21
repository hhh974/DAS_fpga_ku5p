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


module tb_capture_max;
  reg clk_adc=0,ui_clk=0;
  always #2 clk_adc=~clk_adc;
  always #1.571 ui_clk=~ui_clk;
  reg rstn_adc=0,ui_rstn=0,enable=0,valid=1;
  reg cfg_apply_adc=0,cfg_apply_ui=0;
  reg [31:0] cfg_window_cycles_adc=0,cfg_period_cycles_adc=0;
  reg [15:0] cfg_frame_beats_ui=0;
  reg [15:0] mag0=0,mag1=1,ph0=0,ph1=0;
  wire [31:0] fdma_waddr,st_frame_wr_cnt;
  wire [15:0] fdma_wsize;
  wire [255:0] fdma_wdata;
  wire fdma_wareq,fdma_wvalid,fdma_wready;
  reg fdma_wbusy=0;
  wire st_fifo_overflow,st_sample_gap,st_capture_active,st_write_timeout,st_idle;
  wire [1:0] st_writer_state;
  localparam SLOT_BYTES=1004800;
  localparam BASE=32'h01000000;
  polar_capture_writer #(.PERIOD_CLK(55),.WIN_CLK(32),.N_FRAMES(1024),
      .FRAME_BASE(BASE),.STALL_CYCLES(1000),.RUNTIME_CONFIG(1),.SLOT_BYTES(SLOT_BYTES)) dut(.*);
  integer src=0,expected_win=0,expected_period=0;
  integer windows=0,pairs=0,pushed=0,popped=0,transactions=0,responses=0,beat_in_tx=0;
  integer response_delay=0,requested_size=0,j;
  reg block_response=0;
  reg [255:0] build_beat;
  reg [255:0] expected_data[0:99999];
  integer expected_sizes[0:1023];
  integer source_in_frame=0;
  reg last_valid_held=0;
  reg [15:0] prior_size;
  reg [31:0] prior_addr;
  assign fdma_wready=fdma_wbusy && (beat_in_tx<requested_size);
  always @(negedge clk_adc) begin
    src=src+1;
    mag0=src*2; mag1=src*2+1;
    ph0=16'hc000^mag0; ph1=16'h4000^mag1;
  end
  always @(posedge clk_adc) if(rstn_adc && dut.capture_window_adc) begin
    if(dut.cycle_in_period_adc==0) begin
      expected_sizes[windows]=(expected_win+3)/4;
      windows=windows+1;
      source_in_frame=0;
    end
    if(source_in_frame>=expected_win) $fatal(1,"Too many sample pairs in frame");
    if(source_in_frame%4==0) build_beat=0;
    build_beat[(source_in_frame%4)*64+:64]={ph1,mag1,ph0,mag0};
    source_in_frame=source_in_frame+1; pairs=pairs+1;
    if(source_in_frame%4==0 || source_in_frame==expected_win) begin
      expected_data[pushed]=build_beat;
      pushed=pushed+1;
    end
  end
  always @(posedge ui_clk) if(ui_rstn) begin
    if(st_fifo_overflow || st_sample_gap || st_write_timeout)
      $fatal(1,"Unexpected capture fault");
    if(st_frame_wr_cnt>responses) $fatal(1,"Frame published before response");
    if(st_idle && !enable && (fdma_wbusy || st_writer_state!=0 || !dut.fifo_empty || dut.packed_beat_pending_adc || dut.capture_running_adc))
      $fatal(1,"Premature drain idle");
    if(last_valid_held && (fdma_wsize!==prior_size || fdma_waddr!==prior_addr))
      $fatal(1,"FDMA request parameters changed during transaction");
    last_valid_held=fdma_wareq || fdma_wbusy;
    prior_size=fdma_wsize; prior_addr=fdma_waddr;
    if(!fdma_wbusy && fdma_wareq) begin
      if(transactions>=windows) $fatal(1,"Request without source frame");
      if(fdma_waddr!==BASE+transactions*SLOT_BYTES) $fatal(1,"Changed slot stride");
      if(fdma_wsize!==expected_sizes[transactions]) $fatal(1,"Wrong runtime frame size %d expected %d",fdma_wsize,expected_sizes[transactions]);
      requested_size=fdma_wsize;
      transactions=transactions+1; beat_in_tx=0; fdma_wbusy<=1;
    end
    if(fdma_wvalid && fdma_wready) begin
      if(popped>=pushed || fdma_wdata!==expected_data[popped])
        $fatal(1,"Wrong samples or tail padding at beat %d",popped);
      popped=popped+1; beat_in_tx=beat_in_tx+1; response_delay=4;
    end
    if(fdma_wbusy && beat_in_tx==requested_size && !block_response) begin
      if(response_delay==0) begin fdma_wbusy<=0; responses=responses+1; end
      else response_delay=response_delay-1;
    end
  end
  task apply_config(input integer w,input integer p);
    begin
      wait(st_idle);
      if(enable) $fatal(1,"Configuration while enabled");
      expected_win=w; expected_period=p;
      @(negedge clk_adc); cfg_window_cycles_adc=w; cfg_period_cycles_adc=p; cfg_apply_adc=1;
      @(negedge clk_adc); cfg_apply_adc=0;
      @(negedge ui_clk); cfg_frame_beats_ui=(w+3)/4; cfg_apply_ui=1;
      @(negedge ui_clk); cfg_apply_ui=0;
      repeat(6) @(negedge ui_clk);
      if(!st_idle) $fatal(1,"Idle failed to return after config");
    end
  endtask
  task start;
    begin @(negedge clk_adc); enable=1; wait(st_capture_active); end
  endtask
  task stop;
    begin @(negedge clk_adc); enable=0; end
  endtask
  task check(input integer total_frames,input integer total_pairs);
    begin
      wait(st_idle);
      repeat(20) @(negedge clk_adc);
      if(st_frame_wr_cnt!==total_frames || windows!=total_frames || transactions!=total_frames || responses!=total_frames || pairs!=total_pairs || popped!=pushed)
        $fatal(1,"Counts wrong frames=%d windows=%d tx=%d rsp=%d pairs=%d pushed=%d popped=%d",st_frame_wr_cnt,windows,transactions,responses,pairs,pushed,popped);
      $display("PASS: %0d cumulative frames, %0d true sample pairs, %0d padded beats; nextaddr=%h",total_frames,pairs,popped,fdma_waddr);
    end
  endtask
  initial begin
    repeat(8) @(negedge clk_adc); rstn_adc=1;
    @(negedge ui_clk); ui_rstn=1;

    // 502.4 us = 125600 ADC cycles = 251200 polar samples,
    // exactly 31400 256-bit beats = 1004800 bytes, no tail padding.
    apply_config(125600,125600); start();
    wait(windows==2); stop(); check(2,251200);
    if(popped!=62800 || expected_sizes[0]!=31400 || expected_sizes[1]!=31400)
      $fatal(1,"Maximum frame has wrong beat count");
    if(fdma_waddr!==BASE+2*SLOT_BYTES)
      $fatal(1,"Maximum frame fixed stride incorrect");
    $display("PASS: two maximum 502.4us frames, 251200 samples / 31400 beats / 1004800 bytes each, no padding");
    $display("PASS: max full-duty capture stops/drains and preserves next fixed slot address");

    // Units of 100 ns produce all three possible partial-beat lengths.
    apply_config(25,100); start();
    wait(dut.cycle_in_period_adc==7); stop(); check(3,251225);
    if(popped!=62807) $fatal(1,"0.1us length incorrect");
    $display("PASS: 0.1us = 50 samples, seven beats, final one sample pair low64 / high192 zero");

    apply_config(50,100); start();
    wait(dut.cycle_in_period_adc==7); stop(); check(4,251275);
    if(popped!=62820) $fatal(1,"0.2us length incorrect");
    $display("PASS: 0.2us = 100 samples, thirteen beats, final two pairs low128 / high128 zero");

    apply_config(75,100); start();
    wait(dut.cycle_in_period_adc==7); stop(); check(5,251350);
    if(popped!=62839) $fatal(1,"0.3us length incorrect");
    $display("PASS: 0.3us = 150 samples, nineteen beats, final three pairs low192 / high64 zero");
    $display("PASS: actual D RTL checked at ADC 4ns / UI 3.142ns, five frames / 502700 real samples / 62839 beats golden-compared");
    $finish;
  end
  initial begin #2000000; $fatal(1,"Runtime test watchdog"); end
endmodule
