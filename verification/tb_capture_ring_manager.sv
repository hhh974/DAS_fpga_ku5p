`timescale 1ns/1ps
module tb_capture_ring_manager;
    reg clk=0; always #5 clk=~clk;
    reg rstn=0;
    reg [31:0] produced_blocks=0;
    reg capture_active=0, capture_idle=1;
    reg [3:0] capture_faults=0;
    reg [15:0] command_sequence=0;
    wire [31:0] consumed_blocks;
    wire ready,ack_error,read_timeout,write_timeout;
    wire [31:0] meta_waddr,fdma_raddr;
    wire meta_wareq,meta_wvalid,meta_wbusy,meta_wready;
    wire [255:0] meta_wdata;
    wire fdma_rareq,fdma_rready;
    wire [15:0] fdma_rsize;
    reg fdma_rbusy=0;
    wire fdma_rvalid;
    wire [255:0] fdma_rdata;
    localparam [31:0] ACK_MAGIC=32'h314b4341,STATUS_MAGIC=32'h31504143;
    localparam integer TIMEOUT=24;
    capture_ring_manager #(.BLOCK_COUNT(4),.POLL_CYCLES(7),.TIMEOUT_CYCLES(TIMEOUT)) dut(.*);

    // Exercise the actual manager through the actual shared write arbiter.
    wire [31:0] fdma_waddr;
    wire [15:0] fdma_wsize;
    wire fdma_wareq,fdma_wvalid,fdma_wready;
    wire [255:0] fdma_wdata;
    reg fdma_wbusy=0;
    fdma_write_arbiter arb (
        .clk(clk),.rstn(rstn),.data_waddr(32'h00100000),.data_wsize(16'd3),
        .data_wareq(1'b0),.data_wdata(256'd0),.data_wvalid(1'b0),
        .data_wbusy(),.data_wready(),
        .meta_waddr(meta_waddr),.meta_wareq(meta_wareq),.meta_wdata(meta_wdata),
        .meta_wvalid(meta_wvalid),.meta_wbusy(meta_wbusy),.meta_wready(meta_wready),
        .fdma_waddr(fdma_waddr),.fdma_wsize(fdma_wsize),.fdma_wareq(fdma_wareq),
        .fdma_wdata(fdma_wdata),.fdma_wvalid(fdma_wvalid),
        .fdma_wbusy(fdma_wbusy),.fdma_wready(fdma_wready)
    );

    reg allow_wrequest=1,allow_wdata=1,allow_wcomplete=1;
    reg allow_rrequest=1,allow_rdata=1,allow_rcomplete=1;
    reg [255:0] ack_memory=0,status_memory=0;
    reg [255:0] pending_write_data=0,pending_read_data=0;
    reg [31:0] pending_write_addr=0;
    integer write_phase=0,read_phase=0,writes=0,reads=0;
    assign fdma_wready=fdma_wbusy && write_phase==1 && allow_wdata;
    assign fdma_rvalid=fdma_rbusy && read_phase==1 && allow_rdata;
    assign fdma_rdata=pending_read_data;
    always @(posedge clk) begin
        if (!rstn) begin
            fdma_wbusy<=0;fdma_rbusy<=0;write_phase<=0;read_phase<=0;
            ack_memory<=0;status_memory<=0;writes<=0;reads<=0;
        end else begin
            case(write_phase)
                0: if(fdma_wareq && allow_wrequest) begin
                    if(fdma_wsize!==1 || (fdma_waddr!==0 && fdma_waddr!==32'h20))
                        $fatal(1,"Invalid metadata write geometry");
                    pending_write_addr<=fdma_waddr;
                    fdma_wbusy<=1;write_phase<=1;
                end
                1: if(fdma_wvalid && fdma_wready) begin
                    pending_write_data<=fdma_wdata;write_phase<=2;
                end
                2: if(allow_wcomplete) begin
                    if(pending_write_addr==0) ack_memory<=pending_write_data;
                    else status_memory<=pending_write_data;
                    fdma_wbusy<=0;write_phase<=0;writes<=writes+1;
                end
            endcase
            case(read_phase)
                0: if(fdma_rareq && allow_rrequest) begin
                    if(fdma_raddr!==0 || fdma_rsize!==1)
                        $fatal(1,"Invalid ACK read geometry");
                    pending_read_data<=ack_memory;fdma_rbusy<=1;read_phase<=1;
                end
                1: if(fdma_rvalid && fdma_rready) read_phase<=2;
                2: if(allow_rcomplete) begin
                    fdma_rbusy<=0;read_phase<=0;reads<=reads+1;
                end
            endcase
        end
    end

    task ticks(input integer n); begin repeat(n) @(negedge clk); end endtask
    task reset_dut;
        begin
            @(negedge clk);rstn=0;
            allow_wrequest=1;allow_wdata=1;allow_wcomplete=1;
            allow_rrequest=1;allow_rdata=1;allow_rcomplete=1;
            command_sequence=0;produced_blocks=0;capture_active=0;capture_idle=1;capture_faults=0;
            ticks(4);rstn=1;
        end
    endtask
    // Drain any earlier poll first, then hold this ACK read's completion.
    task issue_held_ack(input [31:0] ack_count);
        begin
            @(negedge clk);allow_rrequest=0;allow_rcomplete=1;
            wait(read_phase==0);@(negedge clk);
            ack_memory={160'd0,ack_count,32'd1,ACK_MAGIC};
            allow_rcomplete=0;allow_rrequest=1;
            wait(read_phase==2);@(negedge clk);
            if(pending_read_data[95:64]!==ack_count)
                $fatal(1,"Model did not deliver requested ACK value");
        end
    endtask
    task release_ack;
        begin @(negedge clk);allow_rcomplete=1;ticks(4);end
    endtask

    reg [255:0] expected_snapshot;
    initial begin
        reset_dut();allow_wrequest=0;allow_wdata=0;allow_wcomplete=0;
        ticks(5);
        if(!meta_wareq || meta_waddr!==0 || ready || consumed_blocks!=0)
            $fatal(1,"Initialization request not retained");
        allow_wrequest=1;wait(write_phase==1);ticks(4);
        if(!meta_wvalid || meta_wdata!=={160'd0,32'd0,32'd1,ACK_MAGIC} || ready)
            $fatal(1,"Wrong ACK initialization beat or early ready during data stall");
        allow_wdata=1;wait(write_phase==2);ticks(4);
        if(ready || writes!=0 || !fdma_wbusy)
            $fatal(1,"Manager ready before initialization write completed");
        allow_wcomplete=1;wait(ready);wait(status_memory[31:0]==STATUS_MAGIC);ticks(3);
        expected_snapshot={32'd1,32'd0,32'd0,32'd4,32'd1048576,32'h00100000,32'd1,STATUS_MAGIC};
        if(status_memory!==expected_snapshot)
            $fatal(1,"Initial eight-word status snapshot is incorrect");

        // Snapshot must remain atomic while data is backpressured.
        @(negedge clk);allow_wdata=0;produced_blocks=2;
        capture_active=1;capture_idle=0;capture_faults=4'h5;
        wait(write_phase==1 && pending_write_addr==32'h20);ticks(2);
        expected_snapshot={32'h2f,32'd0,32'd2,32'd4,32'd1048576,32'h00100000,32'd1,STATUS_MAGIC};
        if(meta_wdata!==expected_snapshot) $fatal(1,"Status flag or word layout mismatch");
        produced_blocks=3;capture_active=0;capture_idle=1;capture_faults=0;
        ticks(4);
        if(meta_wdata!==expected_snapshot) $fatal(1,"Status changed mid-transaction");
        allow_wdata=1;
        wait(status_memory[191:160]==3 && status_memory[255:224]==1);ticks(2);

        issue_held_ack(2);ticks(4);
        if(consumed_blocks!==0 || ack_error || !ready)
            $fatal(1,"ACK committed before read completion");
        release_ack();wait(consumed_blocks==2);
        wait(status_memory[223:192]==2);
        $display("PASS: ACK initialization, eight-word stable status, producer update and host ACK jump 0->2 after completion");
        @(negedge clk); command_sequence=16'h1234;
        wait(status_memory[255:240]==16'h1234);
        if(status_memory[239:224]!==16'h0001)
            $fatal(1,"Command acknowledgement changed unrelated status flags");
        @(negedge clk); command_sequence=0;
        wait(status_memory[255:240]==0);
        issue_held_ack(1);release_ack();
        if(!ack_error || ready || consumed_blocks!=2)
            $fatal(1,"Stale ACK accepted or valid credit lost");
        $display("PASS: stale ACK rejected without advancing/reversing consumer");

        reset_dut();wait(ready);@(negedge clk);produced_blocks=1;
        issue_held_ack(2);release_ack();
        if(!ack_error || ready || consumed_blocks!=0)
            $fatal(1,"Future ACK beyond committed data accepted");
        $display("PASS: future ACK rejected and admission disabled");

        reset_dut();allow_wrequest=0;
        ticks(TIMEOUT+5);
        if(!write_timeout || ready || !meta_wareq || fdma_wbusy || writes!=0)
            $fatal(1,"Write-request timeout fabricated completion or dropped request");
        ticks(4);if(!meta_wareq) $fatal(1,"Timed-out write request not held");
        allow_wrequest=1;wait(writes>=1);ticks(4);
        if(ready || !write_timeout) $fatal(1,"Write timeout did not remain sticky");

        reset_dut();allow_wcomplete=0;
        wait(write_phase==2);ticks(TIMEOUT+5);
        if(!write_timeout || ready || !fdma_wbusy || writes!=0)
            $fatal(1,"Write-response timeout fabricated initialization completion");
        allow_wcomplete=1;wait(writes>=1);ticks(3);
        if(ready) $fatal(1,"Late write completion incorrectly cleared timeout");
        $display("PASS: write request/response timeout retains ownership and disables ready");

        reset_dut();allow_rrequest=0;wait(ready);
        wait(fdma_rareq);ticks(TIMEOUT+5);
        if(!read_timeout || ready || !fdma_rareq || fdma_rbusy || consumed_blocks!=0)
            $fatal(1,"Read-request timeout fabricated ACK completion or dropped request");

        reset_dut();wait(ready);@(negedge clk);produced_blocks=2;
        issue_held_ack(2);ticks(TIMEOUT+5);
        if(!read_timeout || ready || !fdma_rbusy || consumed_blocks!=0)
            $fatal(1,"Read-response timeout fabricated ACK completion");
        release_ack();
        if(ready || !read_timeout || consumed_blocks!=2)
            $fatal(1,"Late read completion lost ACK or cleared sticky timeout");
        $display("PASS: read request/response timeout, no false completion, late completion keeps timeout sticky");
        $display("PASS: capture_ring_manager with actual write arbiter and delayed FDMA memory");
        $finish;
    end
    initial begin #200000;$fatal(1,"Ring-manager test watchdog");end
endmodule
