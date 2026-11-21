`timescale 1ns/1ps

// Self-checking, single-outstanding AXI-Lite register integration regression.
// Compile this testbench with axi_lite_reg_slave_lite_v1_0_S00_AXI.v.
// No DUT hierarchy is inspected and no fixed response latency is assumed.
module tb_host_capture;
    localparam integer TIMEOUT_CYCLES = 100;
    reg S_AXI_ACLK = 0;
    always #5 S_AXI_ACLK = ~S_AXI_ACLK;
    reg S_AXI_ARESETN = 0;
    reg [5:0] S_AXI_AWADDR = 0;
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
    reg [5:0] S_AXI_ARADDR = 0;
    reg [2:0] S_AXI_ARPROT = 0;
    reg S_AXI_ARVALID = 0;
    wire S_AXI_ARREADY;
    wire [31:0] S_AXI_RDATA;
    wire [1:0] S_AXI_RRESP;
    wire S_AXI_RVALID;
    reg S_AXI_RREADY = 0;
    wire capture_start, capture_stop;
    wire [31:0] current_frame;
    wire [31:0] user_reg0, user_reg1, user_reg2, user_reg3, user_reg4;

    axi_lite_reg_slave_lite_v1_0_S00_AXI #(
        .C_S_AXI_DATA_WIDTH(32), .C_S_AXI_ADDR_WIDTH(6)
    ) regs (.*);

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

    task automatic send_aw(input [5:0] addr, input integer delay_cycles);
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
            S_AXI_AWADDR = 6'h3c; // Poison idle bus: captured address must be used.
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
    task automatic write_reg(input [5:0] addr, input [31:0] data,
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

    task automatic send_ar(input [5:0] addr);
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
            S_AXI_ARVALID = 0; S_AXI_ARADDR = 6'h3c;
        end
    endtask

    task automatic expect_r(input [31:0] expected);
        integer n;
        begin
            n = 0;
            while (S_AXI_RVALID !== 1'b1 && n < TIMEOUT_CYCLES) begin
                @(negedge S_AXI_ACLK); n = n + 1;
            end
            if (S_AXI_RVALID !== 1'b1) $fatal(1, "R timeout");
            if (S_AXI_RRESP !== 2'b00 || S_AXI_RDATA !== expected)
                $fatal(1, "Read mismatch: expected=%08h actual=%08h RRESP=%b",
                       expected, S_AXI_RDATA, S_AXI_RRESP);
        end
    endtask

    task automatic consume_r(input [31:0] expected);
        begin
            expect_r(expected);
            @(negedge S_AXI_ACLK); S_AXI_RREADY = 1;
            @(posedge S_AXI_ACLK);
            if (S_AXI_RVALID !== 1'b1 || S_AXI_RDATA !== expected)
                $fatal(1, "Read value changed at consumption");
            @(negedge S_AXI_ACLK); S_AXI_RREADY = 0;
        end
    endtask

    task automatic read_reg(input [5:0] addr, input [31:0] expected);
        begin send_ar(addr); consume_r(expected); end
    endtask

    task automatic expect_commands(input integer starts, input integer stops);
        begin
            repeat (4) @(negedge S_AXI_ACLK);
            if (start_count != starts || stop_count != stops)
                $fatal(1, "Command count mismatch: start=%0d/%0d stop=%0d/%0d",
                       start_count, starts, stop_count, stops);
        end
    endtask

    // Configuration writes succeed even for invalid values. Only a real
    // START command validates the pair, returning stable SLVERR on failure.
    task automatic check_start_pair(input [31:0] window_100ns,
                                    input [31:0] frequency_hz,
                                    input bit should_start);
        integer before_starts, before_stops;
        reg [1:0] response;
        begin
            before_starts = start_count; before_stops = stop_count;
            response = should_start ? 2'b00 : 2'b10;
            write_reg(6'h0c, window_100ns, 4'hf, 1);
            write_reg(6'h10, frequency_hz, 4'hf, 2);
            read_reg(6'h0c, window_100ns); read_reg(6'h10, frequency_hz);
            if (user_reg0 !== window_100ns || user_reg1 !== frequency_hz)
                $fatal(1, "Shadow configuration output mismatch");
            expect_commands(before_starts, before_stops);
            fork send_aw(6'h00, 0); send_w(32'h1, 4'h1, 0); join
            wait_b(response);
            repeat (6) begin
                @(negedge S_AXI_ACLK);
                if (S_AXI_BVALID !== 1'b1 || S_AXI_BRESP !== response)
                    $fatal(1, "Configuration START response changed under backpressure");
            end
            consume_b(response);
            expect_commands(before_starts + (should_start ? 1 : 0), before_stops);
        end
    endtask

    // Integrated test: compile tb_capture_runtime.sv as the behavioral FIFO
    // provider, selecting only tb_host_capture as the simulation root.
    reg clk_adc=0, ui_clk=0;
    always #2 clk_adc=~clk_adc;
    always #1.571 ui_clk=~ui_clk;
    reg rstn_adc=0, ui_rstn=0;
    wire enable, cfg_apply_adc, cfg_apply_ui;
    wire [31:0] cfg_window_cycles_adc, cfg_period_cycles_adc;
    wire [15:0] cfg_frame_beats_ui;
    wire st_idle, st_fifo_overflow, st_sample_gap, st_capture_active, st_write_timeout;
    wire [1:0] st_writer_state;
    wire [31:0] st_frame_wr_cnt, fdma_waddr;
    wire [15:0] fdma_wsize;
    wire [255:0] fdma_wdata;
    wire fdma_wareq, fdma_wvalid, fdma_wready;
    reg fdma_wbusy=0;
    wire valid=1'b1;
    reg [15:0] mag0=0, mag1=1, ph0=0, ph1=0;
    localparam [31:0] BASE=32'h01000000;
    localparam integer SLOT_BYTES=1004800;
    assign current_frame=st_frame_wr_cnt; // Deliberately no frame-count CDC in this TB.

    capture_control control (
        .host_clk(S_AXI_ACLK), .host_rstn(S_AXI_ARESETN),
        .capture_start(capture_start), .capture_stop(capture_stop),
        .window_100ns(user_reg0), .frequency_hz(user_reg1),
        .clk_adc(clk_adc), .ui_clk(ui_clk), .idle_ui(st_idle),
        .enable_adc(enable), .cfg_apply_adc(cfg_apply_adc),
        .cfg_window_cycles_adc(cfg_window_cycles_adc),
        .cfg_period_cycles_adc(cfg_period_cycles_adc),
        .cfg_apply_ui(cfg_apply_ui), .cfg_frame_beats_ui(cfg_frame_beats_ui)
    );
    polar_capture_writer #(
        .N_FRAMES(1024), .FRAME_BASE(BASE), .STALL_CYCLES(20000),
        .RUNTIME_CONFIG(1), .SLOT_BYTES(SLOT_BYTES)
    ) writer (.*);

    integer adc_configs=0, ui_configs=0, windows=0;
    integer source_index=0, source_in_frame=0, total_pairs=0;
    integer pushed=0, popped=0, transactions=0, responses=0;
    integer expected_window=0, expected_period=0;
    integer requested_size=0, beat_in_tx=0, response_delay=0;
    reg block_response=1;
    reg [255:0] build_beat;
    reg [255:0] expected_data[0:4095];
    integer expected_sizes[0:7];
    integer expected_windows[0:7];
    integer expected_periods[0:7];
    reg prior_transaction=0;
    reg [15:0] prior_size=0;
    reg [31:0] prior_addr=0;
    assign fdma_wready=fdma_wbusy && beat_in_tx<requested_size;

    always @(negedge clk_adc) begin
        source_index=source_index+1;
        mag0=source_index*2; mag1=source_index*2+1;
        ph0=16'hc000 ^ mag0; ph1=16'h4000 ^ mag1;
    end

    always @(posedge clk_adc) if (rstn_adc) begin
        if (cfg_apply_adc) begin
            if (adc_configs >= 3) $fatal(1,"Unexpected extra ADC configuration");
            if (enable || writer.capture_running_adc || responses!=adc_configs)
                $fatal(1,"ADC configuration applied before old session drained");
            if (cfg_window_cycles_adc!==expected_windows[adc_configs] ||
                cfg_period_cycles_adc!==expected_periods[adc_configs])
                $fatal(1,"Wrong atomic ADC configuration: win=%0d period=%0d session=%0d",
                       cfg_window_cycles_adc,cfg_period_cycles_adc,adc_configs);
            adc_configs=adc_configs+1;
        end
        if (writer.capture_window_adc) begin
            if (writer.cycle_in_period_adc==0) begin
                if (windows>=3 || adc_configs!=windows+1 || ui_configs!=windows+1)
                    $fatal(1,"Window started without both domain configuration acknowledgements");
                expected_window=expected_windows[windows];
                expected_period=expected_periods[windows];
                if (writer.active_window_cycles_adc!==expected_window ||
                    writer.active_period_cycles_adc!==expected_period)
                    $fatal(1,"Wrong active ADC duration/period");
                expected_sizes[windows]=(expected_window+3)/4;
                windows=windows+1; source_in_frame=0;
            end
            if (source_in_frame>=expected_window)
                $fatal(1,"Too many ADC pairs in a window");
            if (source_in_frame%4==0) build_beat=0;
            build_beat[(source_in_frame%4)*64+:64]={ph1,mag1,ph0,mag0};
            source_in_frame=source_in_frame+1; total_pairs=total_pairs+1;
            if (source_in_frame%4==0 || source_in_frame==expected_window) begin
                expected_data[pushed]=build_beat; pushed=pushed+1;
            end
        end
    end

    always @(posedge ui_clk) if (ui_rstn) begin
        if (st_fifo_overflow || st_sample_gap || st_write_timeout)
            $fatal(1,"Integrated capture fault");
        if (cfg_apply_ui) begin
            if (ui_configs>=3 || !st_idle || fdma_wbusy || responses!=ui_configs)
                $fatal(1,"UI frame size changed before old session drained");
            if (cfg_frame_beats_ui!==(expected_windows[ui_configs]+3)/4)
                $fatal(1,"Wrong atomic UI frame-beat configuration");
            ui_configs=ui_configs+1;
        end
        if (st_frame_wr_cnt>responses) $fatal(1,"Frame count advanced before write completion");
        if (st_idle && (fdma_wbusy || st_writer_state!=0 || !writer.fifo_empty))
            $fatal(1,"Premature idle while old write is pending");
        if (prior_transaction && (fdma_waddr!==prior_addr || fdma_wsize!==prior_size))
            $fatal(1,"Changed FDMA parameters during an outstanding transaction");
        prior_transaction=fdma_wareq || fdma_wbusy;
        prior_size=fdma_wsize; prior_addr=fdma_waddr;
        if (!fdma_wbusy && fdma_wareq) begin
            if (transactions>=windows) $fatal(1,"FDMA request without source window");
            if (fdma_waddr!==BASE+transactions*SLOT_BYTES)
                $fatal(1,"Frame slot address/counter was reset or stride changed");
            if (fdma_wsize!==expected_sizes[transactions])
                $fatal(1,"Mixed old/new frame sizes: actual=%0d expected=%0d",
                       fdma_wsize,expected_sizes[transactions]);
            requested_size=fdma_wsize; transactions=transactions+1;
            beat_in_tx=0; fdma_wbusy<=1;
        end
        if (fdma_wvalid && fdma_wready) begin
            if (popped>=pushed || fdma_wdata!==expected_data[popped])
                $fatal(1,"Golden samples or zero tail padding mismatch, beat=%0d",popped);
            popped=popped+1; beat_in_tx=beat_in_tx+1; response_delay=5;
        end
        if (fdma_wbusy && beat_in_tx==requested_size && !block_response) begin
            if (response_delay==0) begin fdma_wbusy<=0; responses=responses+1; end
            else response_delay=response_delay-1;
        end
    end

    initial begin
        expected_windows[0]=250; expected_periods[0]=250;
        expected_windows[1]=750; expected_periods[1]=2500;
        expected_windows[2]=1000; expected_periods[2]=2500;
        repeat(8) @(negedge clk_adc); rstn_adc=1;
        @(negedge ui_clk); ui_rstn=1;
        repeat(5) @(negedge S_AXI_ACLK); S_AXI_ARESETN=1;
        repeat(100) @(negedge clk_adc);
        if (enable || windows!=0 || transactions!=0 || adc_configs!=0 || ui_configs!=0)
            $fatal(1,"Acquisition started before host configuration and START");
        read_reg(6'h08,0);
        write_reg(6'h0c,32'd10,4'hf,1);
        write_reg(6'h10,32'd1000000,4'hf,2);
        write_reg(6'h00,32'd1,4'hf,0);
        wait(windows==1 && writer.cycle_in_period_adc>=20);
        write_reg(6'h04,32'd1,4'hf,1); // STOP well inside the 1 us window.
        write_reg(6'h0c,32'd30,4'hf,2);
        write_reg(6'h10,32'd100000,4'hf,0);
        write_reg(6'h00,32'd1,4'hf,0); // Queue START before old frame/drain finishes.
        // Subsequent shadow writes must not replace the queued START snapshot.
        write_reg(6'h0c,32'd40,4'hf,1);
        write_reg(6'h10,32'd100000,4'hf,2);
        wait(!st_capture_active && st_writer_state==3);
        repeat(80) @(negedge ui_clk);
        if (st_idle || st_frame_wr_cnt!=0 || responses!=0 ||
            adc_configs!=1 || ui_configs!=1 || windows!=1 || fdma_wsize!=63)
            $fatal(1,"Old 63-beat frame was replaced before delayed completion");
        read_reg(6'h08,0);
        @(negedge ui_clk); block_response=0;
        wait(windows==2 && writer.cycle_in_period_adc>=20);
        if (writer.active_window_cycles_adc!=750 || fdma_wsize!=188 || st_frame_wr_cnt!=1)
            $fatal(1,"Second session failed atomic 3 us / 188-beat configuration");
        // Configure during RUNNING; active second-session length must stay 3 us.
        write_reg(6'h0c,32'd40,4'hf,0);
        write_reg(6'h10,32'd100000,4'hf,0);
        if (writer.active_window_cycles_adc!=750 || fdma_wsize!=188)
            $fatal(1,"Live shadow write changed active configuration");
        write_reg(6'h04,32'd1,4'hf,2);
        wait(st_idle && st_frame_wr_cnt==2);
        read_reg(6'h08,2);
        if (windows!=2 || transactions!=2 || responses!=2 ||
            total_pairs!=1000 || pushed!=251 || popped!=251)
            $fatal(1,"First two sessions lost samples or mixed frame boundaries");
        $display("PASS: AXI 1us/1MHz -> delayed drain -> atomic 3us/100kHz; 63+188 golden padded beats");

        write_reg(6'h00,32'd1,4'hf,1);
        wait(windows==3 && writer.cycle_in_period_adc>=20);
        write_reg(6'h04,32'd1,4'hf,0);
        wait(st_idle && st_frame_wr_cnt==3);
        read_reg(6'h08,3);
        repeat(30) @(negedge clk_adc);
        if (windows!=3 || transactions!=3 || responses!=3 || total_pairs!=2000 ||
            pushed!=501 || popped!=501 || fdma_waddr!==BASE+3*SLOT_BYTES)
            $fatal(1,"Final session counts/slot stride mismatch");
        expect_commands(3,3);
        $display("PASS: integrated AXI/control/CDC/capture/FDMA: 3 sessions, 2000 real pairs, 501 beats, preserved counter/1004800-byte stride");
        $finish;
    end
    initial begin #100000; $fatal(1,"Integrated host capture watchdog"); end
endmodule

