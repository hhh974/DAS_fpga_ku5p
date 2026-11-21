`timescale 1ns/1ps

// Unmodified AMD XPM CDC RTL is used. Icarus compile flags -DOBSOLETE
// -DONESPIN omit SVA and vendor GSR unpacked-array force constructs.
module tb_capture_control;
    reg host_clk = 0, clk_adc = 0, ui_clk = 0;
    reg adc_clock_on = 1, ui_clock_on = 1;
    always #2 host_clk = ~host_clk;
    always #2.353 if (adc_clock_on) clk_adc = ~clk_adc;
    always #1.667 if (ui_clock_on) ui_clk = ~ui_clk;
    reg host_rstn = 0, capture_start = 0, capture_stop = 0;
    reg [31:0] window_100ns = 10, frequency_hz = 1000000;
    reg idle_ui = 1;
    wire enable_adc, cfg_apply_adc, cfg_apply_ui;
    wire [31:0] cfg_window_cycles_adc, cfg_period_cycles_adc;
    wire [15:0] cfg_frame_beats_ui;
    capture_control dut (.*);

    integer expected_configs = 0;
    integer expected_window [0:63], expected_period [0:63], expected_beats [0:63];
    integer adc_configs = 0, ui_configs = 0, host_configs = 0, enable_edges = 0;
    integer minimum_enable_config = 1, divide_cycles = 0, completed_divides = 0;
    integer phase_count = 0;
    reg previous_enable = 0, previous_run_request = 0, previous_send = 0;
    reg ack_adc_seen = 0, ack_ui_seen = 0;
    reg [63:0] handshake_snapshot;

    task automatic host_ticks(input integer cycles);
        repeat (cycles) begin
            @(posedge host_clk);
            #0.01;
        end
    endtask

    task automatic add_expected(input integer window_units, input integer hz_value);
        begin
            expected_window[expected_configs] = window_units * 25;
            expected_period[expected_configs] = 250000000 / hz_value;
            expected_beats[expected_configs] = (window_units * 25 + 3) / 4;
            expected_configs = expected_configs + 1;
        end
    endtask

    task automatic start_with(input integer window_units, input integer hz_value);
        begin
            @(negedge host_clk);
            window_100ns = window_units;
            frequency_hz = hz_value;
            capture_start = 1;
            @(negedge host_clk);
            capture_start = 0;
        end
    endtask

    task automatic stop_capture;
        begin
            @(negedge host_clk);
            capture_stop = 1;
            @(negedge host_clk);
            capture_stop = 0;
        end
    endtask

    task automatic await_state(input integer wanted);
        integer attempts;
        begin
            attempts = 0;
            while (dut.state !== wanted && attempts < 1000) begin
                host_ticks(1);
                attempts = attempts + 1;
            end
            if (dut.state !== wanted)
                $fatal(1, "State %0d not reached, got=%0d", wanted, dut.state);
        end
    endtask

    task automatic await_configs(input integer count);
        integer attempts;
        begin
            attempts = 0;
            while ((adc_configs != count || ui_configs != count) && attempts < 1000) begin
                host_ticks(1);
                attempts = attempts + 1;
            end
            if (adc_configs != count || ui_configs != count)
                $fatal(1, "Config timeout, expected=%0d ADC=%0d UI=%0d",
                       count, adc_configs, ui_configs);
        end
    endtask

    task automatic await_enable(input integer value);
        integer attempts;
        begin
            attempts = 0;
            while (enable_adc !== value[0] && attempts < 1000) begin
                host_ticks(1);
                attempts = attempts + 1;
            end
            if (enable_adc !== value[0])
                $fatal(1, "Enable timeout, expected=%0d got=%b", value, enable_adc);
        end
    endtask

    task automatic settle_stopped;
        begin
            stop_capture();
            await_enable(0);
            await_state(0);
            host_ticks(8);
        end
    endtask

    task automatic phase(input string name);
        begin
            phase_count = phase_count + 1;
            $display("CASE %0d %s", phase_count, name);
        end
    endtask

    always @(posedge clk_adc) begin
        if (host_rstn && cfg_apply_adc) begin
            if (adc_configs >= expected_configs)
                $fatal(1, "Unexpected ADC configuration %0d", adc_configs);
            if (cfg_window_cycles_adc !== expected_window[adc_configs] ||
                cfg_period_cycles_adc !== expected_period[adc_configs])
                $fatal(1, "ADC snapshot %0d got window=%0d period=%0d expected=%0d/%0d",
                       adc_configs, cfg_window_cycles_adc, cfg_period_cycles_adc,
                       expected_window[adc_configs], expected_period[adc_configs]);
            adc_configs = adc_configs + 1;
        end
        if (host_rstn && enable_adc && !previous_enable) begin
            if (adc_configs < minimum_enable_config ||
                ui_configs < minimum_enable_config || adc_configs != ui_configs)
                $fatal(1, "Early enable, ADC=%0d UI=%0d minimum=%0d",
                       adc_configs, ui_configs, minimum_enable_config);
            enable_edges = enable_edges + 1;
        end
        previous_enable = enable_adc;
    end

    always @(posedge ui_clk) begin
        if (host_rstn && cfg_apply_ui) begin
            if (ui_configs >= expected_configs)
                $fatal(1, "Unexpected UI configuration %0d", ui_configs);
            if (cfg_frame_beats_ui !== expected_beats[ui_configs])
                $fatal(1, "UI snapshot %0d got beats=%0d expected=%0d",
                       ui_configs, cfg_frame_beats_ui, expected_beats[ui_configs]);
            ui_configs = ui_configs + 1;
        end
    end

    // Host sequencing checks distinguish the 32-cycle restoring divider
    // and both complete four-phase CDC handshakes before enabling.
    always @(posedge host_clk) begin
        if (host_rstn) begin
            if (dut.state == 1) begin
                divide_cycles = divide_cycles + 1;
                if (!capture_stop && dut.division_bit == 31) begin
                    if (divide_cycles != 32)
                        $fatal(1, "Divider took %0d cycles", divide_cycles);
                    completed_divides = completed_divides + 1;
                end
            end else begin
                divide_cycles = 0;
            end
            if (dut.send_config && !previous_send) begin
                if (!dut.idle_host)
                    $fatal(1, "Configuration submitted before DDR writer drained");
                host_configs = host_configs + 1;
                handshake_snapshot = dut.config_cycles;
                ack_adc_seen = 0;
                ack_ui_seen = 0;
            end
            if (dut.send_config && dut.config_cycles !== handshake_snapshot)
                $fatal(1, "Configuration payload changed during CDC handshake");
            if (dut.config_rcv_adc) ack_adc_seen = 1;
            if (dut.config_rcv_ui) ack_ui_seen = 1;
            if (dut.run_request && !previous_run_request) begin
                if (!ack_adc_seen || !ack_ui_seen ||
                    dut.config_rcv_adc || dut.config_rcv_ui || dut.send_config)
                    $fatal(1, "Run before both four-phase handshakes completed");
            end
        end
        previous_send = dut.send_config;
        previous_run_request = dut.run_request;
    end

    integer configs_before, enables_before, index;
    integer test_window_100ns [0:10], test_hz [0:10];
    initial begin
        // ONESPIN omits GSR. Known-low sends fill real CDC pipelines during reset.
        host_ticks(30);
        @(negedge host_clk);
        host_rstn = 1;
        host_ticks(10);

        phase("0.1 us units, floor division, and frame beat ceiling");
        test_window_100ns[0] = 10;    test_hz[0] = 1000000;
        test_window_100ns[1] = 30;    test_hz[1] = 333333;
        test_window_100ns[2] = 170;   test_hz[2] = 12345;
        test_window_100ns[3] = 1280;  test_hz[3] = 5000;
        test_window_100ns[4] = 5023; test_hz[4] = 1990;
        test_window_100ns[5] = 5024; test_hz[5] = 1;
        test_window_100ns[6] = 10;    test_hz[6] = 999983;
        test_window_100ns[7] = 5000; test_hz[7] = 1000;
        test_window_100ns[8] = 70;    test_hz[8] = 142857;
        test_window_100ns[9] = 1;    test_hz[9] = 1000000; // 0.1 us, 25 cycles, 7 beats
        test_window_100ns[10] = 5024; test_hz[10] = 1990;   // 502.4 us, 125600 cycles
        for (index = 0; index < 11; index = index + 1) begin
            add_expected(test_window_100ns[index], test_hz[index]);
            minimum_enable_config = expected_configs;
            start_with(test_window_100ns[index], test_hz[index]);
            await_configs(expected_configs);
            await_enable(1);
            settle_stopped();
        end

        phase("DDR idle blocks configuration while writer is busy");
        idle_ui = 0;
        host_ticks(5);
        add_expected(190, 40000);
        minimum_enable_config = expected_configs;
        configs_before = host_configs;
        start_with(190, 40000);
        await_state(2);
        host_ticks(50);
        if (host_configs != configs_before || enable_adc)
            $fatal(1, "Busy DDR accepted configuration or enabled capture");
        idle_ui = 1;
        await_configs(expected_configs);
        await_enable(1);

        phase("register writes and repeated START during RUNNING preserve snapshot");
        host_ticks(4);
        configs_before = host_configs;
        enables_before = enable_edges;
        start_with(5024, 2);
        @(negedge host_clk);
        window_100ns = 10;
        frequency_hz = 999983;
        host_ticks(60);
        if (host_configs != configs_before || enable_edges != enables_before ||
            cfg_window_cycles_adc != 19 * 250 ||
            cfg_period_cycles_adc != 250000000 / 40000)
            $fatal(1, "RUNNING accepted live register changes");
        settle_stopped();

        phase("ADC acknowledgement alone cannot enable stopped UI clock");
        ui_clock_on = 0;
        add_expected(210, 35000);
        minimum_enable_config = expected_configs;
        start_with(210, 35000);
        await_state(3);
        host_ticks(40);
        if (adc_configs != expected_configs || ui_configs != expected_configs - 1 ||
            enable_adc)
            $fatal(1, "UI clock stop was not respected");
        ui_clock_on = 1;
        await_configs(expected_configs);
        await_enable(1);
        settle_stopped();

        phase("UI acknowledgement alone cannot enable stopped ADC clock");
        adc_clock_on = 0;
        add_expected(230, 30000);
        minimum_enable_config = expected_configs;
        start_with(230, 30000);
        await_state(3);
        host_ticks(40);
        if (ui_configs != expected_configs || adc_configs != expected_configs - 1 ||
            dut.run_request)
            $fatal(1, "ADC clock stop was not respected");
        adc_clock_on = 1;
        await_configs(expected_configs);
        await_enable(1);

        phase("STOP then quick START queues behind old DDR work");
        idle_ui = 0;
        host_ticks(6);
        stop_capture();
        add_expected(310, 25000);
        minimum_enable_config = expected_configs;
        start_with(310, 25000);
        await_enable(0);
        await_state(2);
        configs_before = host_configs;
        host_ticks(40);
        if (host_configs != configs_before || enable_adc)
            $fatal(1, "Quick restart bypassed old-frame drain");
        idle_ui = 1;
        await_configs(expected_configs);
        await_enable(1);
        settle_stopped();

        phase("STOP cancels in-progress division");
        configs_before = host_configs;
        start_with(290, 32000);
        await_state(1);
        host_ticks(9);
        stop_capture();
        await_state(0);
        host_ticks(60);
        if (host_configs != configs_before || enable_adc)
            $fatal(1, "Cancelled divider emitted configuration or run");

        phase("STOP cancels pending writer drain");
        idle_ui = 0;
        host_ticks(5);
        configs_before = host_configs;
        start_with(370, 24000);
        await_state(2);
        stop_capture();
        idle_ui = 1;
        await_state(0);
        host_ticks(40);
        if (host_configs != configs_before || enable_adc)
            $fatal(1, "Cancelled drain request emitted configuration or run");

        phase("STOP during config handshake finishes transfer without enabling");
        ui_clock_on = 0;
        add_expected(410, 20000);
        minimum_enable_config = expected_configs + 1;
        start_with(410, 20000);
        await_state(3);
        host_ticks(12);
        stop_capture();
        host_ticks(20);
        if (!dut.send_config || dut.run_request || enable_adc)
            $fatal(1, "STOP interrupted outstanding CDC transfer incorrectly");
        ui_clock_on = 1;
        await_configs(expected_configs);
        await_state(0);
        host_ticks(20);
        if (enable_adc)
            $fatal(1, "Cancelled configuration enabled capture");

        phase("quick START during cancelled handshake queues second snapshot");
        ui_clock_on = 0;
        add_expected(430, 19000);
        start_with(430, 19000);
        await_state(3);
        host_ticks(12);
        stop_capture();
        add_expected(470, 18000);
        minimum_enable_config = expected_configs;
        start_with(470, 18000);
        @(negedge host_clk);
        window_100ns = 530;
        frequency_hz = 17000;
        host_ticks(30);
        if (enable_adc || dut.run_request)
            $fatal(1, "Queued START enabled before cancelled handshake finished");
        ui_clock_on = 1;
        await_configs(expected_configs);
        await_enable(1);
        settle_stopped();

        phase("invalid values do not submit configuration");
        configs_before = host_configs;
        start_with(0, 1000); host_ticks(80);
        start_with(5025, 100); host_ticks(80);
        start_with(10, 0); host_ticks(80);
        start_with(10, 1000001); host_ticks(80);
        start_with(5000, 2001); host_ticks(80);
        start_with(5024, 1991); host_ticks(80);
        start_with(4295, 1000000); host_ticks(80);
        start_with(5024, 32'hffffffff); host_ticks(80);
        if (host_configs != configs_before || enable_adc)
            $fatal(1, "Invalid parameters escaped controller boundary checks");

        if (adc_configs != expected_configs || ui_configs != expected_configs ||
            host_configs != expected_configs)
            $fatal(1, "Mismatched total snapshots");
        $display("PASS capture_control: %0d cases, %0d atomic configs, %0d full 32-cycle divisions, %0d capture starts",
                 phase_count, expected_configs, completed_divides, enable_edges);
        $finish;
    end

    initial begin
        #500000;
        $fatal(1, "Global controller timeout");
    end
endmodule
