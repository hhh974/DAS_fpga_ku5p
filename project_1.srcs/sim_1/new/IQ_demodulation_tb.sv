`timescale 1ns / 1ps

module IQ_demodulation_tb;

    localparam real PI = 3.14159265358979323846;

    reg clk = 1'b0;
    reg aresetn = 1'b0;
    reg data_valid = 1'b0;
    reg signed [13:0] sample0 = 14'sd0;
    reg signed [13:0] sample1 = 14'sd0;

    wire signed [15:0] i0;
    wire signed [15:0] i1;
    wire signed [15:0] q0;
    wire signed [15:0] q1;
    wire data_out_valid;
    wire signed [15:0] magnitude0;
    wire signed [15:0] phase0;
    wire signed [15:0] magnitude1;
    wire signed [15:0] phase1;
    wire polar_out_valid;
    wire overflow;

    integer stimulus_index = 0;
    integer cycles = 0;
    integer checked = 0;
    integer polar_checked = 0;
    integer magnitude0_value;
    integer magnitude1_value;
    integer i0_value;
    integer i1_value;
    integer q0_value;
    integer q1_value;
    integer magnitude0_squared;
    integer magnitude1_squared;
    integer phase_cross;
    integer cmpy_score_head = 0;
    integer cmpy_score_tail = 0;
    integer cmpy_score_count = 0;
    integer stall_cycles = 0;
    reg stall_injected = 1'b0;
    reg cmpy_output_stalled = 1'b0;
    reg [47:0] prev_cmpy0_output_data;
    reg [47:0] prev_cmpy1_output_data;
    reg signed [21:0] expected_mix_i0 [0:31];
    reg signed [21:0] expected_mix_q0 [0:31];
    reg signed [21:0] expected_mix_i1 [0:31];
    reg signed [21:0] expected_mix_q1 [0:31];

    always #2 clk = ~clk;

    IQ_demodulation dut (
        .I_clk        (clk),
        .I_aresetn    (aresetn),
        .I_data_valid (data_valid),
        .I_sample0    (sample0),
        .I_sample1    (sample1),
        .O_i0         (i0),
        .O_i1         (i1),
        .O_q0         (q0),
        .O_q1         (q1),
        .O_data_valid (data_out_valid),
        .O_magnitude0 (magnitude0),
        .O_phase0     (phase0),
        .O_magnitude1 (magnitude1),
        .O_phase1     (phase1),
        .O_polar_valid(polar_out_valid),
        .O_overflow   (overflow)
    );

    always @(negedge clk) begin
        if (!aresetn) begin
            stimulus_index = 0;
            sample0 = 14'sd0;
            sample1 = 14'sd0;
            data_valid = 1'b0;
        end else begin
            sample0 = $rtoi(5000.0 * $cos(2.0 * PI * 85.0 *
                                          stimulus_index / 500.0));
            sample1 = $rtoi(5000.0 * $cos(2.0 * PI * 85.0 *
                                          (stimulus_index + 1) / 500.0));
            stimulus_index = stimulus_index + 2;
            data_valid = 1'b1;
        end
    end

    initial begin
        #40;
        @(negedge clk);
        aresetn = 1'b1;
    end

    initial begin
        wait (aresetn);
        wait (cycles > 700);
        @(negedge clk);
        force dut.fir_i_s_ready = 1'b0;
        repeat (16) begin
            @(negedge clk);
            stall_cycles = stall_cycles + 1;
        end
        release dut.fir_i_s_ready;
        stall_injected = 1'b1;
    end

    always @(posedge clk) begin
        if (!aresetn) begin
            cycles = 0;
            cmpy_score_head = 0;
            cmpy_score_tail = 0;
            cmpy_score_count = 0;
            cmpy_output_stalled = 1'b0;
        end else begin
            if (dut.cmpy0_output_valid !== dut.cmpy1_output_valid) begin
                $fatal(1, "CMPY output valid signals are not aligned");
            end
            if (dut.fir_i_m_valid !== dut.fir_q_m_valid) begin
                $fatal(1, "I/Q FIR output valid signals are not aligned");
            end
            if (dut.fir_i_input_valid !== dut.fir_q_input_valid) begin
                $fatal(1, "I/Q FIR input valid signals are not paired");
            end
            if (dut.cordic0_tvalid !== dut.cordic1_tvalid) begin
                $fatal(1, "CORDIC output valid signals are not aligned");
            end

            if (dut.cmpy_input_valid && !dut.cmpy_inputs_ready) begin
                $fatal(1, "CMPY input valid asserted without all four input channels ready");
            end
            if (cmpy_output_stalled &&
                (!dut.cmpy0_output_valid || !dut.cmpy1_output_valid ||
                 dut.cmpy0_output_data !== prev_cmpy0_output_data ||
                 dut.cmpy1_output_data !== prev_cmpy1_output_data)) begin
                $fatal(1, "CMPY outputs did not hold valid/data through FIR backpressure");
            end

            cmpy_output_stalled = dut.cmpy0_output_valid &&
                                  !dut.cmpy_output_ready;
            prev_cmpy0_output_data = dut.cmpy0_output_data;
            prev_cmpy1_output_data = dut.cmpy1_output_data;

            if (dut.cmpy0_output_valid && dut.cmpy_output_ready) begin
                if (cmpy_score_count == 0) begin
                    $fatal(1, "Unexpected CMPY output without a queued input");
                end
                if (dut.mix_i0 !== expected_mix_i0[cmpy_score_head] ||
                    dut.mix_q0 !== expected_mix_q0[cmpy_score_head] ||
                    dut.mix_i1 !== expected_mix_i1[cmpy_score_head] ||
                    dut.mix_q1 !== expected_mix_q1[cmpy_score_head]) begin
                    $fatal(1, "CMPY result mismatch: I0=%0d Q0=%0d I1=%0d Q1=%0d",
                           $signed(dut.mix_i0), $signed(dut.mix_q0),
                           $signed(dut.mix_i1), $signed(dut.mix_q1));
                end
                cmpy_score_head = (cmpy_score_head + 1) & 31;
                cmpy_score_count = cmpy_score_count - 1;
            end

            if (dut.cmpy_input_valid) begin
                if (cmpy_score_count == 32) begin
                    $fatal(1, "CMPY scoreboard overflow");
                end
                expected_mix_i0[cmpy_score_tail] =
                    $signed({{8{dut.sample0_d5[13]}}, dut.sample0_d5}) *
                    $signed({{14{dut.cos0[7]}}, dut.cos0});
                expected_mix_q0[cmpy_score_tail] =
                    $signed({{8{dut.sample0_d5[13]}}, dut.sample0_d5}) *
                    $signed({{14{dut.neg_sin0[7]}}, dut.neg_sin0});
                expected_mix_i1[cmpy_score_tail] =
                    $signed({{8{dut.sample1_d5[13]}}, dut.sample1_d5}) *
                    $signed({{14{dut.cos1[7]}}, dut.cos1});
                expected_mix_q1[cmpy_score_tail] =
                    $signed({{8{dut.sample1_d5[13]}}, dut.sample1_d5}) *
                    $signed({{14{dut.neg_sin1[7]}}, dut.neg_sin1});
                cmpy_score_tail = (cmpy_score_tail + 1) & 31;
                cmpy_score_count = cmpy_score_count + 1;
            end

            cycles = cycles + 1;
            if (cycles > 600 && data_out_valid) begin
                i0_value = $signed(i0);
                i1_value = $signed(i1);
                q0_value = $signed(q0);
                q1_value = $signed(q1);
                magnitude0_squared = i0_value * i0_value +
                                     q0_value * q0_value;
                magnitude1_squared = i1_value * i1_value +
                                     q1_value * q1_value;
                phase_cross = i0_value * q1_value - q0_value * i1_value;

                if (magnitude0_squared < 16000000 ||
                    magnitude0_squared > 36000000 ||
                    magnitude1_squared < 16000000 ||
                    magnitude1_squared > 36000000) begin
                    $fatal(1, "IQ magnitude outside calibrated range: I0=%0d Q0=%0d I1=%0d Q1=%0d",
                           i0_value, q0_value, i1_value, q1_value);
                end

                if (phase_cross <= 0) begin
                    $fatal(1, "IQ sample order or Q polarity is incorrect: cross=%0d",
                           phase_cross);
                end

                checked = checked + 1;
            end

            if (cycles > 600 && polar_out_valid) begin
                magnitude0_value = $signed(magnitude0);
                magnitude1_value = $signed(magnitude1);
                if (magnitude0_value < 4000 || magnitude0_value > 6000 ||
                    magnitude1_value < 4000 || magnitude1_value > 6000 ||
                    $isunknown({phase0, phase1})) begin
                    $fatal(1, "Unexpected CORDIC outputs: M0=%0d P0=%0d M1=%0d P1=%0d",
                           magnitude0_value, $signed(phase0),
                           magnitude1_value, $signed(phase1));
                end

                polar_checked = polar_checked + 1;
                if (checked >= 300 && polar_checked >= 300) begin
                    if (!stall_injected || stall_cycles != 16 || !overflow) begin
                        $fatal(1, "Backpressure test did not report dropped input samples");
                    end
                    $display("PASS: CMPY arithmetic, paired FIR handshakes, overflow reporting, and 300 CORDIC outputs.");
                    $finish;
                end
            end

            if (cycles > 1200) begin
                $fatal(1, "Timed out waiting for valid IQ output; checked=%0d",
                       checked);
            end
        end
    end

endmodule
