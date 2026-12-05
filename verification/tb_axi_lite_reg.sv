`timescale 1ns/1ps

// Self-checking, single-outstanding AXI-Lite register integration regression.
// Compile this testbench with axi_lite_reg_slave_lite_v1_0_S00_AXI.v.
// No DUT hierarchy is inspected and no fixed response latency is assumed.
module tb_axi_lite_reg;
    localparam integer TIMEOUT_CYCLES = 100;
    reg S_AXI_ACLK = 0;
    always #5 S_AXI_ACLK = ~S_AXI_ACLK;
    reg S_AXI_ARESETN = 0;
    reg [11:0] S_AXI_AWADDR = 0;
    reg [2:0] S_AXI_AWPROT = 0;
    reg S_AXI_AWVALID = 0;
    wire S_AXI_AWREADY;
    reg [31:0] S_AXI_WDATA = 0;
    reg [3:0] S_AXI_WSTRB = 0;
    reg S_AXI_WVALID = 0;
    wire S_AXI_WREADY;
    wire [1:0] S_AXI_BRESP;
    wire S_AXI_BVALID;
    reg S_AXI_BREADY = 0;
    reg [11:0] S_AXI_ARADDR = 0;
    reg [2:0] S_AXI_ARPROT = 0;
    reg S_AXI_ARVALID = 0;
    wire S_AXI_ARREADY;
    wire [31:0] S_AXI_RDATA;
    wire [1:0] S_AXI_RRESP;
    wire S_AXI_RVALID;
    reg S_AXI_RREADY = 0;
    wire capture_start, capture_stop;
    wire capture_raw_adc;
    wire session_request;
    wire [231:0] session_payload;
    reg session_busy=0;
    reg [895:0] session_response=0;
    wire [31:0] capture_data_mode;
    wire [31:0] window_samples, trigger_delay;
    reg capture_busy=0, capture_ready=1, capture_empty=1;
    reg [31:0] capture_status=0;

    axi_lite_reg_slave_lite_v1_0_S00_AXI #(
        .C_S_AXI_DATA_WIDTH(32), .C_S_AXI_ADDR_WIDTH(12)
    ) dut (.*);

    integer start_count = 0, stop_count = 0;
    integer aw_count = 0, w_count = 0, b_count = 0;
    integer ar_count = 0, r_count = 0;
    reg prior_b_stalled = 0, prior_r_stalled = 0;
    reg [1:0] prior_bresp = 0, prior_rresp = 0;
    reg [31:0] prior_rdata = 0;
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            start_count = 0; stop_count = 0;
            aw_count = 0; w_count = 0; b_count = 0;
            ar_count = 0; r_count = 0;
            prior_b_stalled = 0; prior_r_stalled = 0;
        end else begin
            if (capture_start === 1'b1) start_count = start_count + 1;
            if (capture_stop === 1'b1) stop_count = stop_count + 1;
            if (capture_start === 1'bx || capture_stop === 1'bx)
                $fatal(1, "Unknown command output after reset");
            if (S_AXI_AWVALID && S_AXI_AWREADY) aw_count = aw_count + 1;
            if (S_AXI_WVALID && S_AXI_WREADY) w_count = w_count + 1;
            if (S_AXI_BVALID && S_AXI_BREADY) b_count = b_count + 1;
            if (S_AXI_ARVALID && S_AXI_ARREADY) ar_count = ar_count + 1;
            if (S_AXI_RVALID && S_AXI_RREADY) r_count = r_count + 1;
            if (prior_b_stalled &&
                (S_AXI_BVALID !== 1'b1 || S_AXI_BRESP !== prior_bresp))
                $fatal(1, "Write response changed while stalled");
            if (prior_r_stalled &&
                (S_AXI_RVALID !== 1'b1 || S_AXI_RDATA !== prior_rdata ||
                 S_AXI_RRESP !== prior_rresp))
                $fatal(1, "Read snapshot changed while stalled");
            prior_b_stalled = S_AXI_BVALID && !S_AXI_BREADY;
            prior_r_stalled = S_AXI_RVALID && !S_AXI_RREADY;
            prior_bresp = S_AXI_BRESP;
            prior_rresp = S_AXI_RRESP;
            prior_rdata = S_AXI_RDATA;
        end
    end

    task automatic send_aw(input [11:0] addr, input integer delay_cycles);
        integer n; reg accepted;
        begin
            repeat (delay_cycles) @(negedge S_AXI_ACLK);
            @(negedge S_AXI_ACLK);
            S_AXI_AWADDR = addr; S_AXI_AWVALID = 1;
            accepted = 0;
            for (n = 0; n < TIMEOUT_CYCLES && !accepted; n = n + 1) begin
                @(posedge S_AXI_ACLK);
                accepted = (S_AXI_AWREADY === 1'b1);
            end
            if (!accepted) $fatal(1, "AW timeout, address=%h", addr);
            @(negedge S_AXI_ACLK);
            S_AXI_AWVALID = 0;
            S_AXI_AWADDR = 12'h3c; // Poison idle bus: captured address must be used.
        end
    endtask

    task automatic send_w(input [31:0] data, input [3:0] strb,
                          input integer delay_cycles);
        integer n; reg accepted;
        begin
            repeat (delay_cycles) @(negedge S_AXI_ACLK);
            @(negedge S_AXI_ACLK);
            S_AXI_WDATA = data; S_AXI_WSTRB = strb; S_AXI_WVALID = 1;
            accepted = 0;
            for (n = 0; n < TIMEOUT_CYCLES && !accepted; n = n + 1) begin
                @(posedge S_AXI_ACLK);
                accepted = (S_AXI_WREADY === 1'b1);
            end
            if (!accepted) $fatal(1, "W timeout");
            @(negedge S_AXI_ACLK);
            S_AXI_WVALID = 0; S_AXI_WDATA = 32'hdeadbeef; S_AXI_WSTRB = 0;
        end
    endtask

    task automatic wait_b(input [1:0] expected_resp = 2'b00);
        integer n;
        begin
            n = 0;
            while (S_AXI_BVALID !== 1'b1 && n < TIMEOUT_CYCLES) begin
                @(negedge S_AXI_ACLK); n = n + 1;
            end
            if (S_AXI_BVALID !== 1'b1) $fatal(1, "B timeout");
            if (S_AXI_BRESP !== expected_resp)
                $fatal(1, "Unexpected BRESP=%b expected=%b", S_AXI_BRESP, expected_resp);
        end
    endtask

    task automatic consume_b(input [1:0] expected_resp = 2'b00);
        begin
            wait_b(expected_resp);
            @(negedge S_AXI_ACLK); S_AXI_BREADY = 1;
            @(posedge S_AXI_ACLK);
            if (S_AXI_BVALID !== 1'b1) $fatal(1, "BVALID dropped before consumption");
            @(negedge S_AXI_ACLK); S_AXI_BREADY = 0;
        end
    endtask

    // order: 0 simultaneous, 1 AW first, 2 W first.
    task automatic write_reg(input [11:0] addr, input [31:0] data,
                             input [3:0] strb, input integer order,
                             input [1:0] expected_resp = 2'b00);
        begin
            fork
                send_aw(addr, order == 2 ? 6 : 0);
                send_w(data, strb, order == 1 ? 6 : 0);
            join
            consume_b(expected_resp);
        end
    endtask

    task automatic send_ar(input [11:0] addr);
        integer n; reg accepted;
        begin
            @(negedge S_AXI_ACLK);
            S_AXI_ARADDR = addr; S_AXI_ARVALID = 1;
            accepted = 0;
            for (n = 0; n < TIMEOUT_CYCLES && !accepted; n = n + 1) begin
                @(posedge S_AXI_ACLK);
                accepted = (S_AXI_ARREADY === 1'b1);
            end
            if (!accepted) $fatal(1, "AR timeout, address=%h", addr);
            @(negedge S_AXI_ACLK);
            S_AXI_ARVALID = 0; S_AXI_ARADDR = 12'h3c;
        end
    endtask

    task automatic expect_r(input [31:0] expected, input [1:0] expected_resp = 2'b00);
        integer n;
        begin
            n = 0;
            while (S_AXI_RVALID !== 1'b1 && n < TIMEOUT_CYCLES) begin
                @(negedge S_AXI_ACLK); n = n + 1;
            end
            if (S_AXI_RVALID !== 1'b1) $fatal(1, "R timeout");
            if (S_AXI_RRESP !== expected_resp || S_AXI_RDATA !== expected)
                $fatal(1, "Read mismatch: expected=%08h actual=%08h RRESP=%b",
                       expected, S_AXI_RDATA, S_AXI_RRESP);
        end
    endtask

    task automatic consume_r(input [31:0] expected, input [1:0] expected_resp = 2'b00);
        begin
            expect_r(expected, expected_resp);
            @(negedge S_AXI_ACLK); S_AXI_RREADY = 1;
            @(posedge S_AXI_ACLK);
            if (S_AXI_RVALID !== 1'b1 || S_AXI_RDATA !== expected)
                $fatal(1, "Read value changed at consumption");
            @(negedge S_AXI_ACLK); S_AXI_RREADY = 0;
        end
    endtask

    task automatic read_reg(input [11:0] addr, input [31:0] expected, input [1:0] expected_resp = 2'b00);
        begin send_ar(addr); consume_r(expected, expected_resp); end
    endtask

    task automatic expect_commands(input integer starts, input integer stops);
        begin
            repeat (4) @(negedge S_AXI_ACLK);
            if (start_count != starts || stop_count != stops)
                $fatal(1, "Command count mismatch: start=%0d/%0d stop=%0d/%0d",
                       start_count, starts, stop_count, stops);
        end
    endtask

    task automatic check_unmapped_stalled(input [11:0] addr);
        begin
            fork send_aw(addr,0);send_w(32'h1,4'hf,0);join
            wait_b(2'b10);
            repeat(6) begin
                @(negedge S_AXI_ACLK);
                if(S_AXI_BVALID!==1'b1 || S_AXI_BRESP!==2'b10 || capture_start || capture_stop)
                    $fatal(1,"High address aliased command or lost stalled B response: %h",addr);
            end
            consume_b(2'b10);
            send_ar(addr);expect_r(0,2'b10);
            repeat(6) begin
                @(negedge S_AXI_ACLK);
                if(S_AXI_RVALID!==1'b1 || S_AXI_RRESP!==2'b10 || S_AXI_RDATA!==0)
                    $fatal(1,"High address lost stalled SLVERR read: %h",addr);
            end
            consume_r(0,2'b10);
        end
    endtask

    integer address;
    initial begin
        repeat(5) @(negedge S_AXI_ACLK);
        S_AXI_ARESETN=1;
        expect_commands(0,0);
        read_reg(12'h00,0); read_reg(12'h04,0);

        // W first is buffered, never executed against the stale reset address.
        send_w(32'h1,4'h1,0);
        repeat(6) @(negedge S_AXI_ACLK);
        if (S_AXI_BVALID || start_count!=0 || stop_count!=0)
            $fatal(1,"W-only transfer caused a response or phantom command");
        send_aw(12'h04,0); consume_b();
        expect_commands(0,1);

        // No configuration prerequisites: START works directly after reset.
        write_reg(12'h00,32'h1,4'hf,1);
        expect_commands(1,1);
        write_reg(12'h04,32'h1,4'hf,0);
        expect_commands(1,2);
        write_reg(12'h00,32'h1,4'hf,2);
        expect_commands(2,2);
        // All non-command and masked writes to mapped addresses are no-ops.
        write_reg(12'h00,32'h1,4'b1110,0);
        write_reg(12'h04,32'h1,4'b0000,1);
        write_reg(12'h00,32'hfffffffe,4'hf,2);
        write_reg(12'h04,32'h0,4'hf,0);
        expect_commands(2,2);

        // Enumerate all 64 byte addresses, rejecting unmapped registers and
        // misaligned aliases. Even zero-strobe writes to holes return SLVERR.
        for (address=0; address<64; address=address+1) begin
            if (address==8) begin
                read_reg(address,5000);
            end else if (address==0 || address==4 || address==12 || address==16 || address==20) begin
                read_reg(address,0);
            end else if (address==28 || address==36) begin
                write_reg(address,32'hffffffff,4'hf,address%3,2'b10);
                read_reg(address,0);
            end else if (address==32) begin
                write_reg(address,32'hffffffff,4'hf,address%3,2'b10);
                read_reg(address,32'h31534553);
            end else if (address==40 || address==44 || address==48) begin
                write_reg(address,32'hffffffff,4'hf,address%3,2'b10);
                read_reg(address,address==40 ? 3 : address==44 ? 28 : 7);
            end else begin
                write_reg(address,32'hffffffff,4'hf,address%3,2'b10);
                read_reg(address,0,2'b10);
            end
        end
        write_reg(12'h18,32'h0,4'h0,0,2'b10);
        check_unmapped_stalled(12'h0f0);
        check_unmapped_stalled(12'h100);
        check_unmapped_stalled(12'hffc);
        expect_commands(2,2);

        for(address=0;address<28;address=address+1)
            session_response[address*32+:32]=32'hab000000+address;
        for(address=0;address<28;address=address+1)
            read_reg('h80+address*4,32'hab000000+address);
        send_ar('hec);expect_r(32'hab00001b);
        session_response[895:864]=32'h12345678;
        consume_r(32'hab00001b);read_reg('hec,32'h12345678);

        // 模式寄存器：默认幅相、读快照、字节使能、非法枚举及安全切换。
        if(capture_raw_adc!==0) $fatal(1,"Raw mode must reset to polar");
        send_ar(12'h14); expect_r(0);
        write_reg(12'h14,1,4'h1,1);
        if(capture_raw_adc!==1) $fatal(1,"Raw mode output missing");
        consume_r(0); read_reg(12'h14,1);
        write_reg(12'h14,32'h00000100,4'h2,2,2'b10); // 高字节保留位不能置位
        write_reg(12'h14,3,4'h1,0,2'b10);
        read_reg(12'h14,1);
        write_reg(12'h14,2,4'h1,0);read_reg(12'h14,2);
        if(capture_raw_adc!==1) $fatal(1,"XY must retain RAW category flag");
        read_reg(12'h28,3);read_reg(12'h2c,28);read_reg(12'h30,7);
        write_reg(12'h14,1,4'h1,0);
        capture_busy=1;
        write_reg(12'h14,0,4'h1,0,2'b10);
        write_reg(12'h14,1,4'h1,1,2'b10);
        write_reg(12'h14,0,4'h0,2); // 零WSTRB仍为无操作
        capture_busy=0; capture_empty=0;
        write_reg(12'h14,0,4'h1,2,2'b10);
        write_reg(12'h14,1,4'h1,1); // 相同模式不改变旧帧解释
        capture_empty=1;
        write_reg(12'h14,0,4'hf,0); read_reg(12'h14,0);
        if(capture_raw_adc!==0) $fatal(1,"Mode switch back to polar failed");

        // Hold SLVERR B response while another valid command waits for a slot.
        fork send_aw(12'h1c,0); send_w(32'h1,4'h1,0); join
        wait_b(2'b10);
        fork
            send_aw(12'h00,0);
            send_w(32'h1,4'h1,0);
            begin
                repeat(6) begin
                    @(posedge S_AXI_ACLK);
                    if (S_AXI_AWREADY!==1'b0 || S_AXI_WREADY!==1'b0 ||
                        S_AXI_BRESP!==2'b10)
                        $fatal(1,"SLVERR response did not stall subsequent write");
                end
                consume_b(2'b10);
            end
        join
        consume_b();
        expect_commands(3,2);

        // Hold OK B response while the next STOP waits; no duplicate pulses.
        fork send_aw(12'h00,0); send_w(32'h1,4'h1,0); join
        wait_b();
        fork
            send_aw(12'h04,0);
            send_w(32'h1,4'h1,0);
            begin
                repeat(6) begin
                    @(posedge S_AXI_ACLK);
                    if (S_AXI_AWREADY!==1'b0 || S_AXI_WREADY!==1'b0)
                        $fatal(1,"Accepted write while previous B occupied slot");
                end
                consume_b();
            end
        join
        consume_b();
        expect_commands(4,3);

        // Hold an unmapped read's SLVERR while a valid next AR waits.
        send_ar(12'h18); expect_r(0,2'b10);
        fork
            send_ar(12'h00);
            begin
                repeat(6) begin
                    @(posedge S_AXI_ACLK);
                    if (S_AXI_ARREADY!==1'b0 || S_AXI_RRESP!==2'b10 || S_AXI_RDATA!==0)
                        $fatal(1,"Unmapped read response changed while stalled");
                end
                consume_r(0,2'b10);
            end
        join
        consume_r(0);
        // Hold a valid command read while an unmapped address waits.
        send_ar(12'h04); expect_r(0);
        fork
            send_ar(12'h3c);
            begin
                repeat(6) begin
                    @(posedge S_AXI_ACLK);
                    if (S_AXI_ARREADY!==1'b0 || S_AXI_RRESP!==2'b00 || S_AXI_RDATA!==0)
                        $fatal(1,"Mapped read response changed while stalled");
                end
                consume_r(0);
            end
        join
        consume_r(0,2'b10);
        expect_commands(4,3);
        repeat(10) @(negedge S_AXI_ACLK);
        if (aw_count!=w_count || w_count!=b_count || ar_count!=r_count ||
            S_AXI_BVALID!==1'b0 || S_AXI_RVALID!==1'b0)
            $fatal(1,"Lost or extra AXI transaction");
        $display("PASS: AXI mode default/read snapshot/WSTRB/illegal/busy/unread guards, 12-bit decode and stalled responses; writes=%0d reads=%0d starts=%0d stops=%0d",
                 b_count,r_count,start_count,stop_count);
        $finish;
    end
    initial begin #1000000; $fatal(1,"START/STOP-only AXI watchdog"); end
endmodule

