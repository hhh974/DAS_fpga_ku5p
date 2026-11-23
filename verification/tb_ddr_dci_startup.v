`timescale 1ns / 1ps

// 使用真实 UNISIM DCIRESET 检查启动脉宽、锁定等待和锁定丢失后的复位。
module tb_ddr_dci_startup;
    reg  clk_ref = 1'b0;
    wire mig_reset;
    integer clock_index;
    time released_at;

    always #5 clk_ref = ~clk_ref;
    ddr_dci_startup dut (.clk_ref(clk_ref), .mig_reset(mig_reset));

    initial begin
        #1;
        if (mig_reset !== 1'b1) $fatal(1, "MIG must start in reset");
        for (clock_index = 0; clock_index < 31; clock_index = clock_index + 1) begin
            @(posedge clk_ref); #1;
            if (dut.reset_dci !== 1'b1 || mig_reset !== 1'b1)
                $fatal(1, "DCI pulse ended before 32 reference edges");
        end
        @(posedge clk_ref); #1;
        if (dut.reset_dci !== 1'b0 || mig_reset !== 1'b1)
            $fatal(1, "MIG released before asynchronous DCI lock");
        released_at = $time;
        if (released_at < 310) $fatal(1, "DCI reset pulse shorter than startup contract");
        wait (dut.locked_dci === 1'b1);
        if (mig_reset !== 1'b1) $fatal(1, "Missing LOCKED synchronizer latency");
        repeat (4) @(posedge clk_ref);
        #1;
        if (mig_reset !== 1'b0) $fatal(1, "MIG not released after confirmed lock");
        repeat (100) @(posedge clk_ref);
        if (dut.reset_dci !== 1'b0) $fatal(1, "Startup counter retriggered DCI reset");
        force dut.locked_dci = 1'b0;
        repeat (4) @(posedge clk_ref); #1;
        if (mig_reset !== 1'b1) $fatal(1, "MIG remained active after loss of DCI lock");
        release dut.locked_dci;
        repeat (4) @(posedge clk_ref); #1;
        if (mig_reset !== 1'b0) $fatal(1, "MIG did not recover after lock returned");
        $display("PASS tb_ddr_dci_startup: pulse, lock wait, no retrigger, lock loss");
        $finish;
    end

    initial begin
        #100000;
        $fatal(1, "DCI startup timeout");
    end
endmodule
