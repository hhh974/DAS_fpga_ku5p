`timescale 1ns / 1ps

// 采集会话管理：请求与响应使用完整CDC握手，快照只在UI域同拍锁定。
// INIT仅在停止、无未读帧、内部事务排空后清理采集状态；不复位XDMA或MIG。
module capture_session_control #(
    parameter integer TIMEOUT_CYCLES = 1000000,
    parameter integer EXTENDED_CONFIG = 0 // 新工程从完整已提交模式生成快照
) (
    input               host_clk            , // PCIe AXI-Lite时钟
    input               host_rstn           , // PCIe域同步复位
    input               request             , // 寄存器提交单拍
    input  [231:0]      request_payload     , // seq/op/ACK64/token128
    output              busy                , // 请求完整往返尚未结束
    output [895:0]      response            , // 同拍冻结的28字返回寄存器
    input               ui_clk              , // DDR UI时钟
    input               ui_rstn             , // DDR UI同步复位
    input               adc_clk             , // ADC处理时钟
    input               stopped             , // 配置状态机已完成STOP
    input               capture_idle        , // 采样、FIFO和数据写入全部排空
    input               cursor_idle         , // 消费位置CDC完整握手已结束
    input               mailbox_idle        , // 元数据在途事务已结束
    input               ring_ready          , // 邮箱初始化已完成
    input  [63:0]       produced            , // 完整权威产生计数
    input  [31:0]       flags               , // 与DDR状态邮箱一致
    input  [31:0]       samples             , // 已提交的窗口点数
    input  [31:0]       delay_cycles        , // 已提交的延迟
    input  [31:0]       stride              , // DDR帧跨度
    input  [31:0]       slots               , // 当前完整槽数
    output [63:0]      consumed            , // 完整权威消费计数
    output              valid_host          , // 主机域会话有效标志
    output              pause_ui            , // 禁止新增管理事务以等待排空
    output              clear_ui            , // 仅采集管理域清理保持电平
    output              clear_host          , // 主机域采集配置清理
    output              clear_adc           , // ADC域采集管理清理
    input  [31:0]       data_mode             // 唯一提交边沿生效的模式
);
    //-------------状态参数区域-------------//
    localparam [2:0] H_IDLE = 0, H_SEND = 1, H_RELEASE = 2, H_REPLY = 3;
    localparam [3:0] U_IDLE = 0, U_CHECK = 1, U_QUIET = 2, U_CLEAR = 3,
                     U_RELEASE = 4, U_READY = 5, U_SNAPSHOT = 6, U_SEND = 7, U_ACK = 8;

    //-------------主机域完整握手-------------//
    reg  [2:0]   host_state, host_next;
    reg  [231:0] command_host;
    reg          command_send;
    wire         command_received;
    wire [231:0] command_ui;
    wire         command_valid;
    wire [895:0] reply_host;
    wire         reply_valid;
    wire         ui_idle_host;
    reg  [895:0] response_o;
    reg          reply_seen;

    assign busy     = (host_state != H_IDLE) || request || !ui_idle_host;
    assign response = response_o;
    always @(posedge host_clk) begin
        if (!host_rstn) host_state <= H_IDLE;
        else host_state <= host_next;
    end
    always @(*) begin
        host_next = host_state;
        case (host_state)
            H_IDLE:    if (request) host_next = H_SEND;
            H_SEND:    if (command_received) host_next = H_RELEASE;
            H_RELEASE: if (!command_received) host_next = H_REPLY;
            H_REPLY:   if (reply_valid || reply_seen) host_next = H_IDLE;
            default:   host_next = H_IDLE;
        endcase
    end
    // 响应可能早于请求握手撤销到达，先保存，再由主机状态机退出。
    always @(posedge host_clk) begin
        if (!host_rstn) begin
            command_host <= 0;
            command_send <= 0;
            response_o   <= 0;
            reply_seen   <= 0;
        end else begin
            if (host_state == H_IDLE && request) begin
                command_host <= request_payload;
                command_send <= 1;
                reply_seen   <= 0;
            end
            if (command_received) command_send <= 0;
            if (reply_valid) begin
                response_o <= reply_host;
                reply_seen <= 1;
            end
        end
    end

    //-------------UI域会话状态-------------//
    reg [3:0]   ui_state, ui_next;
    reg [231:0] command;
    reg [127:0] session_id;
    reg [63:0]  consumed_o;
    reg         session_valid;
    reg         clearing;
    reg         pausing;
    reg [31:0]  result_code;
    reg [31:0]  wait_count;
    reg [895:0] snapshot;
    reg         reply_send;
    wire        reply_received;
    wire        host_clear_ack;
    wire        adc_clear_ack;
    wire        host_alive_ui;
    wire        can_initialize;
    wire        expired;
    wire [7:0]  operation;
    wire [127:0] requested_id;
    wire [63:0] ack_value;
    wire [31:0] committed_mode;
    wire        hard_fault;
    wire        clear_safe;
    wire        recovery_ack_safe;
    reg  [3:0]  quiet_confirm;

    assign committed_mode = EXTENDED_CONFIG ? data_mode : {31'd0, flags[14]};
    assign hard_fault = |(flags & 32'h000083b8);
    assign clear_safe = can_initialize && cursor_idle && mailbox_idle && !hard_fault &&
                        host_alive_ui && requested_id != 0 && requested_id != session_id;
    // 源错误/溢出后只允许停止排空后的可信前缀；写超时、B错误和邮箱故障拒绝ACK。
    assign recovery_ack_safe = !(flags & 32'h000083a0) &&
                               (!(flags & 32'h00000018) || (stopped && capture_idle));
    always @(posedge ui_clk) begin
        if (!ui_rstn || ui_state != U_QUIET || !clear_safe) quiet_confirm <= 0;
        else quiet_confirm <= {quiet_confirm[2:0], 1'b1};
    end

    assign consumed       = consumed_o;
    assign pause_ui       = pausing;
    assign clear_ui       = clearing;
    assign operation      = command[199:192];
    assign requested_id   = command[127:0];
    assign ack_value      = command[191:128];
    assign can_initialize = stopped && capture_idle && (produced == consumed_o);
    assign expired        = wait_count >= TIMEOUT_CYCLES - 1;

    always @(posedge ui_clk) begin
        if (!ui_rstn) ui_state <= U_IDLE;
        else ui_state <= ui_next;
    end
    always @(*) begin
        ui_next = ui_state;
        case (ui_state)
            U_IDLE: if (command_valid) ui_next = U_CHECK;
            U_CHECK: begin
                if (operation == 2 && can_initialize && requested_id != 0 &&
                    requested_id != session_id && !hard_fault) ui_next = U_QUIET;
                else ui_next = U_SNAPSHOT;
            end
            U_QUIET: begin
                if (hard_fault || !can_initialize || !host_alive_ui) ui_next = U_SNAPSHOT;
                else if (clear_safe && (&quiet_confirm)) ui_next = U_CLEAR;
                else if (expired) ui_next = U_SNAPSHOT;
            end
            U_CLEAR: begin
                if (host_clear_ack && adc_clear_ack) ui_next = U_RELEASE;
                else if (expired) ui_next = U_SNAPSHOT;
            end
            U_RELEASE: begin
                if (!host_clear_ack && !adc_clear_ack) ui_next = U_READY;
                else if (expired) ui_next = U_SNAPSHOT;
            end
            U_READY: begin
                if (hard_fault || (ring_ready && capture_idle && produced == 0)) ui_next = U_SNAPSHOT;
                else if (expired) ui_next = U_SNAPSHOT;
            end
            U_SNAPSHOT: ui_next = U_SEND;
            U_SEND: if (reply_received) ui_next = U_ACK;
            U_ACK: if (!reply_received && !command_valid) ui_next = U_IDLE;
            default: ui_next = U_IDLE;
        endcase
    end
    // 每项命令串行执行。会话ID只在完整清理和邮箱重新就绪后提交。
    always @(posedge ui_clk) begin
        if (!ui_rstn) begin
            command       <= 0;
            session_id    <= 0;
            consumed_o    <= 0;
            session_valid <= 0;
            clearing      <= 0;
            pausing       <= 0;
            result_code   <= 0;
            wait_count    <= 0;
            snapshot      <= 0;
            reply_send    <= 0;
        end else begin
            if (!host_alive_ui) session_valid <= 0;
            if (ui_state != ui_next) wait_count <= 0;
            else if (!expired) wait_count <= wait_count + 1'b1;
            case (ui_state)
                U_IDLE: if (command_valid) begin
                    command     <= command_ui;
                    result_code <= 0;
                end
                U_CHECK: begin
                    if (operation == 2) begin
                        if (!can_initialize || hard_fault) result_code <= 1;
                        else if (requested_id == 0 || requested_id == session_id) result_code <= 2;
                        else pausing <= 1;
                    end else if (operation == 3) begin
                        if (!session_valid || requested_id != session_id) result_code <= 3;
                        else if (!recovery_ack_safe) result_code <= 7;
                        else if (ack_value < consumed_o || ack_value > produced) result_code <= 4;
                        else consumed_o <= ack_value;
                    end else if (operation != 1) result_code <= 5;
                end
                U_QUIET: begin
                    // 与next-state使用同一屏障，迟到的最后B错误优先于clear。
                    if (hard_fault || !can_initialize || !host_alive_ui) begin
                        result_code <= 1;
                        pausing     <= 0;
                    end else if (clear_safe && (&quiet_confirm)) begin
                        clearing      <= 1;
                        session_valid <= 0;
                        consumed_o    <= 0;
                    end else if (expired) begin
                        result_code <= 6;
                        pausing     <= 0;
                    end
                end
                U_CLEAR: begin
                    if (host_clear_ack && adc_clear_ack) clearing <= 0;
                    else if (expired) result_code <= 6; // 缺时钟时保持清理，禁止采集
                end
                U_RELEASE: begin
                    if (!host_clear_ack && !adc_clear_ack) pausing <= 0;
                    else if (expired) result_code <= 6;
                end
                U_READY: begin
                    if (hard_fault) begin
                        result_code   <= 1;
                        session_valid <= 0;
                    end else if (ring_ready && capture_idle && produced == 0) begin
                        session_id    <= requested_id;
                        session_valid <= host_alive_ui;
                    end else if (expired) result_code <= 6;
                end
                U_SNAPSHOT: begin
                    // 快照同时发布模式与输出采样率，窗口点数仍表示500 MS/s源时间。
                    snapshot <= {32'd16, 32'd14,
                                 (committed_mode == 2 ? (samples << 2) : committed_mode == 1 ? (samples << 1) : samples),
                                 32'd500000000, (committed_mode == 2 ? 32'd1 : 32'd0),
                                 (committed_mode == 0 ? 32'd2 : 32'd1),
                                 (committed_mode == 2 ? 32'd3 : 32'd1),
                                 (committed_mode == 2 ? 32'd2 : 32'd1),
                                 (committed_mode != 0 ? 32'd500000000 : 32'd125000000),
                                 {31'd0, session_valid}, committed_mode, flags,
                                 slots, stride, delay_cycles, samples, session_id,
                                 consumed_o, produced, result_code, command[231:200],
                                 32'd3, 32'h31534553};
                end
                U_SEND: reply_send <= !reply_received;
                U_ACK: reply_send <= 0;
            endcase
        end
    end

    //-------------完整总线与复位确认跨域-------------//
    xpm_cdc_handshake #(.WIDTH(232), .DEST_EXT_HSK(0), .INIT_SYNC_FF(1)) u_command_cdc (
        .src_clk(host_clk), .src_in(command_host), .src_send(command_send), .src_rcv(command_received),
        .dest_clk(ui_clk), .dest_out(command_ui), .dest_req(command_valid), .dest_ack(1'b0)
    );
    xpm_cdc_handshake #(.WIDTH(896), .DEST_EXT_HSK(0), .INIT_SYNC_FF(1)) u_reply_cdc (
        .src_clk(ui_clk), .src_in(snapshot), .src_send(reply_send), .src_rcv(reply_received),
        .dest_clk(host_clk), .dest_out(reply_host), .dest_req(reply_valid), .dest_ack(1'b0)
    );
    xpm_cdc_single #(.SRC_INPUT_REG(1), .INIT_SYNC_FF(1)) u_idle_cdc (
        .src_clk(ui_clk), .src_in(ui_state == U_IDLE), .dest_clk(host_clk), .dest_out(ui_idle_host)
    );
    xpm_cdc_single #(.SRC_INPUT_REG(0), .INIT_SYNC_FF(1)) u_valid_cdc (
        .src_clk(ui_clk), .src_in(session_valid), .dest_clk(host_clk), .dest_out(valid_host)
    );
    xpm_cdc_single #(.SRC_INPUT_REG(1), .INIT_SYNC_FF(1)) u_host_alive (
        .src_clk(host_clk), .src_in(host_rstn), .dest_clk(ui_clk), .dest_out(host_alive_ui)
    );
    xpm_cdc_single #(.SRC_INPUT_REG(0), .INIT_SYNC_FF(1)) u_clear_host (
        .src_clk(ui_clk), .src_in(clearing), .dest_clk(host_clk), .dest_out(clear_host)
    );
    xpm_cdc_single #(.SRC_INPUT_REG(0), .INIT_SYNC_FF(1)) u_clear_adc (
        .src_clk(ui_clk), .src_in(clearing), .dest_clk(adc_clk), .dest_out(clear_adc)
    );
    xpm_cdc_single #(.SRC_INPUT_REG(0), .INIT_SYNC_FF(1)) u_host_ack (
        .src_clk(host_clk), .src_in(clear_host), .dest_clk(ui_clk), .dest_out(host_clear_ack)
    );
    xpm_cdc_single #(.SRC_INPUT_REG(0), .INIT_SYNC_FF(1)) u_adc_ack (
        .src_clk(adc_clk), .src_in(clear_adc), .dest_clk(ui_clk), .dest_out(adc_clear_ack)
    );
endmodule
