`timescale 1ns / 1ps

module IQ_demodulation (
    input  wire                    I_clk,
    input  wire                    I_aresetn,
    input  wire                    I_data_valid,
    input  wire signed [13:0]      I_sample0,
    input  wire signed [13:0]      I_sample1,
    output wire signed [15:0]      O_i0,
    output wire signed [15:0]      O_i1,
    output wire signed [15:0]      O_q0,
    output wire signed [15:0]      O_q1,
    output wire                    O_data_valid,
    output wire signed [15:0]      O_magnitude0,
    output wire signed [15:0]      O_phase0,
    output wire signed [15:0]      O_magnitude1,
    output wire signed [15:0]      O_phase1,
    output wire                    O_polar_valid,
    output reg                     O_overflow
);

    reg signed [13:0] sample0_d0;
    reg signed [13:0] sample0_d1;
    reg signed [13:0] sample0_d2;
    reg signed [13:0] sample0_d3;
    reg signed [13:0] sample0_d4;
    reg signed [13:0] sample0_d5;
    reg signed [13:0] sample1_d0;
    reg signed [13:0] sample1_d1;
    reg signed [13:0] sample1_d2;
    reg signed [13:0] sample1_d3;
    reg signed [13:0] sample1_d4;
    reg signed [13:0] sample1_d5;
    reg [5:0]         valid_pipe;

    always @(posedge I_clk or negedge I_aresetn) begin
        if (!I_aresetn) begin
            sample0_d0 <= 14'sd0;
            sample0_d1 <= 14'sd0;
            sample0_d2 <= 14'sd0;
            sample0_d3 <= 14'sd0;
            sample0_d4 <= 14'sd0;
            sample0_d5 <= 14'sd0;
            sample1_d0 <= 14'sd0;
            sample1_d1 <= 14'sd0;
            sample1_d2 <= 14'sd0;
            sample1_d3 <= 14'sd0;
            sample1_d4 <= 14'sd0;
            sample1_d5 <= 14'sd0;
            valid_pipe <= 6'b0;
        end else begin
            sample0_d0 <= I_sample0;
            sample0_d1 <= sample0_d0;
            sample0_d2 <= sample0_d1;
            sample0_d3 <= sample0_d2;
            sample0_d4 <= sample0_d3;
            sample0_d5 <= sample0_d4;
            sample1_d0 <= I_sample1;
            sample1_d1 <= sample1_d0;
            sample1_d2 <= sample1_d1;
            sample1_d3 <= sample1_d2;
            sample1_d4 <= sample1_d3;
            sample1_d5 <= sample1_d4;
            valid_pipe <= {valid_pipe[4:0], I_data_valid};
        end
    end

    wire [15:0] dds0_tdata;
    wire [15:0] dds1_tdata;
    wire        dds0_tvalid;
    wire        dds1_tvalid;
    wire        dds0_phase_tvalid;
    wire [31:0] dds0_phase_tdata;
    wire signed [7:0] cos0 = dds0_tdata[7:0];
    wire signed [7:0] neg_sin0 = dds0_tdata[15:8];
    wire signed [7:0] cos1 = dds1_tdata[7:0];
    wire signed [7:0] neg_sin1 = dds1_tdata[15:8];

    dds_compiler_0 dds_sample0 (
        .aclk               (I_clk),
        .aresetn            (I_aresetn),
        .m_axis_data_tvalid (dds0_tvalid),
        .m_axis_data_tready (1'b1),
        .m_axis_data_tdata  (dds0_tdata),
        .m_axis_phase_tvalid(dds0_phase_tvalid),
        .m_axis_phase_tready(1'b1),
        .m_axis_phase_tdata (dds0_phase_tdata)
    );

    dds_compiler_1 dds_sample1 (
        .aclk               (I_clk),
        .aresetn            (I_aresetn),
        .m_axis_data_tvalid (dds1_tvalid),
        .m_axis_data_tready (1'b1),
        .m_axis_data_tdata  (dds1_tdata)
    );

    wire        cmpy0_a_ready;
    wire        cmpy0_b_ready;
    wire        cmpy1_a_ready;
    wire        cmpy1_b_ready;
    wire        cmpy0_output_valid;
    wire        cmpy1_output_valid;
    wire [47:0] cmpy0_output_data;
    wire [47:0] cmpy1_output_data;
    wire        fir_i_s_ready;
    wire        fir_q_s_ready;
    wire        cmpy_output_ready;

    wire cmpy_inputs_ready = cmpy0_a_ready && cmpy0_b_ready &&
                             cmpy1_a_ready && cmpy1_b_ready;
    wire cmpy_source_valid = valid_pipe[5] &&
                             dds0_tvalid && dds1_tvalid;
    wire cmpy_input_valid = cmpy_source_valid && cmpy_inputs_ready;

    always @(posedge I_clk or negedge I_aresetn) begin
        if (!I_aresetn)
            O_overflow <= 1'b0;
        else if (cmpy_source_valid && !cmpy_inputs_ready)
            O_overflow <= 1'b1;
    end

    // CMPY packs the real component in the least-significant field.
    // The sample is real-only; the DDS output supplies the complex LO.
    cmpy_0 cmpy_sample0 (
        .aclk               (I_clk),
        .aresetn            (I_aresetn),
        .s_axis_a_tvalid    (cmpy_input_valid),
        .s_axis_a_tready    (cmpy0_a_ready),
        .s_axis_a_tdata     ({2'b00, 14'b0, 2'b00, sample0_d5}),
        .s_axis_b_tvalid    (cmpy_input_valid),
        .s_axis_b_tready    (cmpy0_b_ready),
        .s_axis_b_tdata     ({neg_sin0, cos0}),
        .m_axis_dout_tvalid (cmpy0_output_valid),
        .m_axis_dout_tready (cmpy_output_ready),
        .m_axis_dout_tdata  (cmpy0_output_data)
    );

    cmpy_0 cmpy_sample1 (
        .aclk               (I_clk),
        .aresetn            (I_aresetn),
        .s_axis_a_tvalid    (cmpy_input_valid),
        .s_axis_a_tready    (cmpy1_a_ready),
        .s_axis_a_tdata     ({2'b00, 14'b0, 2'b00, sample1_d5}),
        .s_axis_b_tvalid    (cmpy_input_valid),
        .s_axis_b_tready    (cmpy1_b_ready),
        .s_axis_b_tdata     ({neg_sin1, cos1}),
        .m_axis_dout_tvalid (cmpy1_output_valid),
        .m_axis_dout_tready (cmpy_output_ready),
        .m_axis_dout_tdata  (cmpy1_output_data)
    );

    wire signed [21:0] mix_i0 = $signed(cmpy0_output_data[21:0]);
    wire signed [21:0] mix_q0 = $signed(cmpy0_output_data[45:24]);
    wire signed [21:0] mix_i1 = $signed(cmpy1_output_data[21:0]);
    wire signed [21:0] mix_q1 = $signed(cmpy1_output_data[45:24]);

    wire        fir_i_m_valid;
    wire        fir_q_m_valid;
    wire [95:0] fir_i_m_data;
    wire [95:0] fir_q_m_data;
    wire        fir_s_valid = cmpy0_output_valid && cmpy1_output_valid;
    wire        fir_pair_ready = fir_i_s_ready && fir_q_s_ready;
    wire        fir_i_input_valid = fir_s_valid && fir_pair_ready;
    wire        fir_q_input_valid = fir_s_valid && fir_pair_ready;
    assign cmpy_output_ready = fir_s_valid &&
                               fir_pair_ready;

    // Both CMPY results are held until both FIRs can accept the paired samples.
    iq_fir_i fir_i (
        .aresetn          (I_aresetn),
        .aclk             (I_clk),
        .s_axis_data_tvalid(fir_i_input_valid),
        .s_axis_data_tready(fir_i_s_ready),
        .s_axis_data_tdata({{2{mix_i1[21]}}, mix_i1, {{2{mix_i0[21]}}, mix_i0}}),
        .m_axis_data_tvalid(fir_i_m_valid),
        .m_axis_data_tdata (fir_i_m_data)
    );

    iq_fir_q fir_q (
        .aresetn          (I_aresetn),
        .aclk             (I_clk),
        .s_axis_data_tvalid(fir_q_input_valid),
        .s_axis_data_tready(fir_q_s_ready),
        .s_axis_data_tdata({{2{mix_q1[21]}}, mix_q1, {{2{mix_q0[21]}}, mix_q0}}),
        .m_axis_data_tvalid(fir_q_m_valid),
        .m_axis_data_tdata (fir_q_m_data)
    );

    assign O_i0 = fir_i_m_data[40:25];
    assign O_i1 = fir_i_m_data[88:73];
    assign O_q0 = fir_q_m_data[40:25];
    assign O_q1 = fir_q_m_data[88:73];
    assign O_data_valid = fir_i_m_valid && fir_q_m_valid;

    wire [31:0] cordic0_tdata;
    wire [31:0] cordic1_tdata;
    wire        cordic0_tvalid;
    wire        cordic1_tvalid;

    cordic_phase_mag cordic_sample0 (
        .aclk                       (I_clk),
        .s_axis_cartesian_tvalid    (O_data_valid),
        .s_axis_cartesian_tdata     ({O_q0, O_i0}),
        .m_axis_dout_tvalid         (cordic0_tvalid),
        .m_axis_dout_tdata          (cordic0_tdata)
    );

    cordic_phase_mag cordic_sample1 (
        .aclk                       (I_clk),
        .s_axis_cartesian_tvalid    (O_data_valid),
        .s_axis_cartesian_tdata     ({O_q1, O_i1}),
        .m_axis_dout_tvalid         (cordic1_tvalid),
        .m_axis_dout_tdata          (cordic1_tdata)
    );

    assign O_magnitude0 = cordic0_tdata[15:0];
    assign O_phase0 = cordic0_tdata[31:16];
    assign O_magnitude1 = cordic1_tdata[15:0];
    assign O_phase1 = cordic1_tdata[31:16];
    assign O_polar_valid = cordic0_tvalid && cordic1_tvalid;

endmodule
