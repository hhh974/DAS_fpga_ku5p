`timescale 1ns/1ps
module tb_fdma_write_arbiter;
    reg clk=0;always #5 clk=~clk;
    reg rstn=0;
    reg [31:0] data_waddr=32'h00100000,meta_waddr=32'h20;
    reg [15:0] data_wsize=3;
    reg data_wareq=0,data_wvalid=0,meta_wareq=0,meta_wvalid=0;
    reg [255:0] data_wdata=256'hda7a,meta_wdata=256'hcafe;
    wire data_wbusy,data_wready,meta_wbusy,meta_wready;
    wire [31:0] fdma_waddr;
    wire [15:0] fdma_wsize;
    wire fdma_wareq,fdma_wvalid;
    wire [255:0] fdma_wdata;
    reg fdma_wbusy=0,fdma_wready=0;
    fdma_write_arbiter dut(.*);
    task ticks(input integer n);begin repeat(n) @(negedge clk);end endtask
    task expect_meta;
        begin
            if(fdma_waddr!==meta_waddr || fdma_wsize!==1 || fdma_wdata!==meta_wdata ||
               data_wbusy!==0 || data_wready!==0 ||
               meta_wbusy!==fdma_wbusy || meta_wready!==fdma_wready)
                $fatal(1,"Metadata routing or isolation incorrect");
        end
    endtask
    task expect_data;
        begin
            if(fdma_waddr!==data_waddr || fdma_wsize!==data_wsize || fdma_wdata!==data_wdata ||
               meta_wbusy!==0 || meta_wready!==0 ||
               data_wbusy!==fdma_wbusy || data_wready!==fdma_wready)
                $fatal(1,"Data routing or isolation incorrect");
        end
    endtask
    initial begin
        ticks(4);rstn=1;data_wareq=1;meta_wareq=1;
        ticks(2);expect_meta();
        repeat(5) begin ticks(1);expect_meta();if(!fdma_wareq)$fatal(1,"Request dropped before acceptance");end
        fdma_wbusy=1;ticks(2);expect_meta();meta_wareq=0;meta_wvalid=1;
        ticks(2);expect_meta();if(!fdma_wvalid)$fatal(1,"Metadata payload missing");
        fdma_wready=1;ticks(1);meta_wvalid=0;
        repeat(5) begin ticks(1);expect_meta();if(data_wbusy||data_wready)$fatal(1,"Metadata response ownership leaked");end
        fdma_wready=0;fdma_wbusy=0;
        ticks(3);expect_data();if(!fdma_wareq)$fatal(1,"Queued data not selected after metadata completed");
        fdma_wbusy=1;ticks(2);data_wareq=0;data_wvalid=1;
        meta_wareq=1;meta_wvalid=1; // Higher priority arrived after DATA already owns FDMA.
        fdma_wready=1;
        repeat(3) begin ticks(1);expect_data();if(!fdma_wvalid)$fatal(1,"Data beat interrupted");data_wdata=data_wdata+1;end
        data_wvalid=0;
        repeat(5) begin ticks(1);expect_data();if(meta_wbusy||meta_wready)$fatal(1,"Data response ownership leaked");end
        fdma_wready=0;fdma_wbusy=0;ticks(3);
        expect_meta();if(!fdma_wareq)$fatal(1,"Queued metadata not granted at next boundary");
        fdma_wbusy=1;ticks(2);meta_wareq=0;fdma_wready=1;ticks(1);meta_wvalid=0;
        ticks(2);expect_meta();fdma_wbusy=0;fdma_wready=0;ticks(3);
        if(fdma_wareq||fdma_wvalid||data_wbusy||data_wready||meta_wbusy||meta_wready)
            $fatal(1,"Idle arbiter leaked transaction handshake");
        $display("PASS: metadata boundary priority, retained request/data/B ownership, no preemption or cross-client busy/ready leakage");
        $finish;
    end
    initial begin #10000;$fatal(1,"Arbiter test watchdog");end
endmodule
