`timescale 1ns / 1ps

// 上位机先配置 0.1 µs 定点编码 / Hz，再发送 START。STOP 等当前周期及 DDR 在途写完成。
// 配置只在旧帧排空后跨域提交，两个域均确认后才开放新一轮采集。
module capture_control #(
    parameter integer ADC_CLK_HZ = 250000000,
    parameter integer MAX_WINDOW_100NS = 5024
) (
    input  wire        host_clk,
    input  wire        host_rstn,
    input  wire        capture_start,
    input  wire        capture_stop,
    input  wire [31:0] window_100ns,
    input  wire [31:0] frequency_hz,

    input  wire        clk_adc,
    input  wire        ui_clk,
    input  wire        idle_ui,
    output wire        enable_adc,
    output wire        cfg_apply_adc,
    output wire [31:0] cfg_window_cycles_adc,
    output wire [31:0] cfg_period_cycles_adc,
    output wire        cfg_apply_ui,
    output wire [15:0] cfg_frame_beats_ui
);
    localparam [2:0] IDLE         = 3'd0;
    localparam [2:0] DIVIDE       = 3'd1;
    localparam [2:0] WAIT_DRAIN   = 3'd2;
    localparam [2:0] SEND_CONFIG  = 3'd3;
    localparam [2:0] WAIT_ACK_LOW = 3'd4;
    localparam [2:0] RUNNING      = 3'd5;
    localparam integer CYCLES_PER_100NS = ADC_CLK_HZ / 10000000;

    reg [2:0] state = IDLE;
    reg run_request = 1'b0;
    reg desired_run = 1'b0;
    reg start_pending = 1'b0;
    reg [31:0] pending_window_100ns;
    reg [31:0] pending_frequency_hz;
    reg [31:0] window_cycles;
    reg [63:0] config_cycles;
    reg send_config = 1'b0;
    wire config_rcv_adc;
    wire config_rcv_ui;
    wire idle_host;

    // 逐位除法只在启动时运行32拍，避免250MHz域出现组合32位除法器。
    reg [31:0] dividend;
    reg [31:0] divisor;
    reg [31:0] quotient;
    reg [31:0] remainder;
    reg [5:0] division_bit;
    wire [32:0] shifted_remainder = {remainder, dividend[31]};
    wire quotient_bit = shifted_remainder >= {1'b0, divisor};
    wire [32:0] next_remainder = quotient_bit ?
        shifted_remainder - {1'b0, divisor} : shifted_remainder;
    wire [31:0] next_quotient = {quotient[30:0], quotient_bit};

    // 和寄存器端采用相同边界，避免无效参数进入配置握手。
    wire [32:0] requested_occupancy_100ns_hz =
        pending_window_100ns[12:0] * pending_frequency_hz[19:0];
    wire pending_parameters_valid =
        pending_window_100ns >= 1 && pending_window_100ns <= MAX_WINDOW_100NS &&
        pending_frequency_hz >= 1 && pending_frequency_hz <= 1000000 &&
        requested_occupancy_100ns_hz <= 10000000;

    xpm_cdc_single #(
        .DEST_SYNC_FF(2), .INIT_SYNC_FF(1), .SRC_INPUT_REG(0)
    ) u_idle_cdc (
        .src_clk(ui_clk), .src_in(idle_ui),
        .dest_clk(host_clk), .dest_out(idle_host)
    );

    xpm_cdc_single #(
        .DEST_SYNC_FF(2), .INIT_SYNC_FF(1), .SRC_INPUT_REG(0)
    ) u_enable_cdc (
        .src_clk(host_clk), .src_in(run_request),
        .dest_clk(clk_adc), .dest_out(enable_adc)
    );

    xpm_cdc_handshake #(
        .WIDTH(64), .DEST_EXT_HSK(0), .DEST_SYNC_FF(2),
        .SRC_SYNC_FF(2), .INIT_SYNC_FF(1)
    ) u_adc_config_cdc (
        .src_clk(host_clk), .src_in(config_cycles),
        .src_send(send_config), .src_rcv(config_rcv_adc),
        .dest_clk(clk_adc),
        .dest_out({cfg_window_cycles_adc, cfg_period_cycles_adc}),
        .dest_req(cfg_apply_adc), .dest_ack(1'b0)
    );

    // ceil(window_cycles/4)，每个256位拍包含4对幅相点。
    wire [15:0] config_frame_beats = (config_cycles[63:32] + 32'd3) >> 2;
    xpm_cdc_handshake #(
        .WIDTH(16), .DEST_EXT_HSK(0), .DEST_SYNC_FF(2),
        .SRC_SYNC_FF(2), .INIT_SYNC_FF(1)
    ) u_ui_config_cdc (
        .src_clk(host_clk), .src_in(config_frame_beats),
        .src_send(send_config), .src_rcv(config_rcv_ui),
        .dest_clk(ui_clk), .dest_out(cfg_frame_beats_ui),
        .dest_req(cfg_apply_ui), .dest_ack(1'b0)
    );

    always @(posedge host_clk) begin
        if (!host_rstn) begin
            state         <= IDLE;
            run_request   <= 1'b0;
            desired_run   <= 1'b0;
            start_pending <= 1'b0;
            send_config   <= 1'b0;
        end else begin
            if (capture_stop) begin
                desired_run   <= 1'b0;
                run_request   <= 1'b0;
                start_pending <= 1'b0;
            end else if (capture_start && (state == IDLE || !desired_run)) begin
                // STOP后的新START可排队；在途握手中的参数保持原值。
                pending_window_100ns    <= window_100ns;
                pending_frequency_hz <= frequency_hz;
                start_pending        <= 1'b1;
            end

            case (state)
                IDLE: begin
                    run_request <= 1'b0;
                    if (start_pending && !capture_stop &&
                        !config_rcv_adc && !config_rcv_ui) begin
                        start_pending <= 1'b0;
                        if (pending_parameters_valid) begin
                            desired_run   <= 1'b1;
                            window_cycles <= pending_window_100ns * CYCLES_PER_100NS;
                            dividend      <= ADC_CLK_HZ;
                            divisor       <= pending_frequency_hz;
                            quotient      <= 0;
                            remainder     <= 0;
                            division_bit  <= 0;
                            state         <= DIVIDE;
                        end
                    end
                end

                DIVIDE: begin
                    if (capture_stop) begin
                        state <= IDLE;
                    end else begin
                        dividend <= {dividend[30:0], 1'b0};
                        quotient <= next_quotient;
                        remainder <= next_remainder[31:0];
                        division_bit <= division_bit + 1'b1;
                        if (division_bit == 31) begin
                            config_cycles <= {window_cycles, next_quotient};
                            state <= WAIT_DRAIN;
                        end
                    end
                end

                WAIT_DRAIN: begin
                    if (capture_stop)
                        state <= IDLE;
                    else if (idle_host) begin
                        send_config <= 1'b1;
                        state <= SEND_CONFIG;
                    end
                end

                SEND_CONFIG: begin
                    if (config_rcv_adc && config_rcv_ui) begin
                        send_config <= 1'b0;
                        state <= WAIT_ACK_LOW;
                    end
                end

                WAIT_ACK_LOW: begin
                    if (!config_rcv_adc && !config_rcv_ui) begin
                        if (desired_run && !capture_stop) begin
                            run_request <= 1'b1;
                            state <= RUNNING;
                        end else begin
                            state <= IDLE;
                        end
                    end
                end

                RUNNING: begin
                    if (capture_stop)
                        state <= IDLE;
                end

                default: begin
                    state       <= IDLE;
                    run_request <= 1'b0;
                    send_config <= 1'b0;
                end
            endcase
        end
    end

    // synthesis translate_off
    initial begin
        if (ADC_CLK_HZ % 10000000 != 0 || CYCLES_PER_100NS < 1 ||
            MAX_WINDOW_100NS < 1 || MAX_WINDOW_100NS > 8191)
            $fatal(1, "Invalid ADC clock or capture range");
    end
    // synthesis translate_on
endmodule
