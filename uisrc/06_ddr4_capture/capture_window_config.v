`timescale 1ns / 1ps

////////////////////////////////////English///////////////////////////////////////
// Company:         User project; owner unspecified
// Engineer:        AI-assisted RTL work
// Create Date:     2026/11/21
// Design Name:     capture_window_config
// Module Name:     capture_window_config
// Description:     External-sync window capture control; see module specification.
// Simulations:     verification/WINDOW_CAPTURE_VALIDATION.md
// Referrences:     spec/capture_window_config_spec.md
// Dependencies:    Existing project clock, reset and interface contracts
// Version:         V1.0
// Revision Date:   2026/11/21
// History:
// Time             Version     Revised by        Contents
// 2026/11/21       V1.0        AI-assisted       Configurable synchronized windows.
///////////////////////////////////Chinese////////////////////////////////////////
// 版权归属:        用户工程，权利人未指定
// 开发人员:        AI 辅助实现
// 创建日期:        2026年11月21日
// 设计名称:        capture_window_config
// 模块名称:        capture_window_config
// 模块说明:        主机参数握手、DDR环几何计算与ADC武装。
// 仿真工程:        verification/WINDOW_CAPTURE_VALIDATION.md
// 参考资料:        spec/capture_window_config_spec.md
// 依赖文件:        保持本工程既有时钟、复位和接口合同
// 当前版本:        V1.0
// 修订日期:        2026年11月21日
// 修订历史:
// 时间             版本        修订人            修订内容
// 2026年11月21日   V1.0        AI 辅助           实现外部同步及可配置窗口

// 外部同步窗口的配置提交：主机锁定参数，UI 域计算紧密环几何，ADC 确认后武装。
// 复位仅清除本次运行状态；正常 STOP/START 不清除 DDR 累计帧游标。
// 规格及周期示意见 spec/capture_window_config_spec.md。
module capture_window_config #(
    parameter [31:0] DATA_BASE       = 32'h0010_0000 , // 数据区起点
    parameter [31:0] DATA_BYTES      = 32'h7ff0_0000 , // 首1MiB之外的完整DDR容量
    parameter [31:0] DEFAULT_SAMPLES = 32'd5000      , // 默认10us
    parameter integer EXTENDED_CONFIG = 0             // 新工程使用完整模式与64位游标
) (
    // PCIe AXI-Lite 域，参数写入由寄存器模块在 busy 期间拒绝。
    input                                        host_clk                    , // PCIe AXI-Lite 时钟，主机命令及配置来源
    input                                        host_rstn                   , // 主机域低有效同步复位
    input                                        start_command               , // START 单拍，锁定本次窗口参数
    input                                        stop_command                , // STOP 单拍，优先撤销运行请求
    input        [31:0]                          cfg_samples_host            , // 主机样点数，busy 期间由 AXI-Lite 拒绝修改
    input        [31:0]                          cfg_delay_host              , // 主机触发延迟，单位为 ADC 处理周期
    output                                       busy_host                   , // 配置开始至停止排空完成期间保持高
    output                                       ready_host                  , // DDR 邮箱就绪的主机域同步状态
    output                                       empty_host                  , // 链路空闲且已发布数据全部被消费
    output       [31:0]                          status_host                 , // 各域状态位同步快照，位定义见 README

    // DDR 域，必须等上次写入排空才能提交新几何。
    input                                        ui_clk                      , // DDR FDMA 时钟，几何计算及写游标所属域
    input                                        ui_rstn                     , // DDR 域低有效同步复位
    input                                        ready_ui                    , // DDR 邮箱初始化完成且无邮箱通道故障
    input                                        idle_ui                     , // ADC、FIFO 和 FDMA 全链路已经排空
    input        [31:0]                          produced_ui                 , // 已完成写应答的累计正常帧数，低32位
    input        [31:0]                          consumed_ui                 , // 主机已确认接收的累计帧数，低32位
    input        [7:0]                           fault_status_ui             , // 溢出、缺拍、超时、环满及邮箱故障位
    input                                        armed_ui                    , // 采集端可接受外部同步沿
    input                                        overrun_ui                  , // 延迟或窗口内出现额外同步沿
    output                                       cfg_apply_ui                , // 几何稳定后单拍提交给 DDR 写入器
    output       [31:0]                          samples_ui                  , // 已提交的每窗口样点数
    output       [31:0]                          slot_bytes_ui               , // 已提交的槽跨度；幅相每点4B，原始每点2B并对齐32B
    output       [31:0]                          slot_count_ui               , // 数据区可容纳的完整窗口数
    output       [31:0]                          first_addr_ui               , // 本次 START 的下一帧写地址，保持累计位置
    output       [31:0]                          last_addr_ui                , // 当前几何最后一个环槽的起始地址
    output                                       config_error_ui             , // 拒绝不安全或非法配置，保持到下一次 START
    output                                       config_busy_ui              , // 配置计算、握手或退出确认尚未完成

    // ADC 域，握手载荷先稳定，然后才允许 enable_adc 上升。
    input                                        clk_adc                     , // 250 MHz 样点处理时钟，每拍两个样点
    output                                       enable_adc                  , // ADC 配置载荷已确认后才拉高的武装请求
    output       [31:0]                          samples_adc                 , // 握手送达 ADC 域的稳定窗口点数
    output       [31:0]                          delay_adc                   , // 握手送达 ADC 域的稳定延迟周期数
    output       [31:0]                          slot_count_adc              , // 握手送达 ADC 域的稳定环容量
    input                                        cfg_raw_adc_host            , // 主机选择：0幅相，1原始CHA
    output                                       raw_adc_ui                  , // 已提交模式，与DDR槽几何一起生效
    output                                       raw_adc_adc                 , // ADC握手载荷中的模式，武装前稳定
    output                                       session_stopped             , // 主机STOP已完成UI状态机退出
    output       [31:0]                          session_delay               , // UI域已提交触发延迟
    input        [31:0]                          cfg_mode_host               , // 完整模式值，0幅相/1单路RAW/2双路RAW
    input        [63:0]                          produced_total_ui           , // 会话权威产生游标
    input        [63:0]                          consumed_total_ui           , // 会话权威消费游标
    output       [31:0]                          mode_ui                     , // 与N/D/几何同边沿提交
    output       [ 1:0]                          mode_adc                      // ADC握手载荷中的模式
);
    //-------------状态参数区域-------------//
    localparam [1:0] H_IDLE    = 2'd0;
    localparam [1:0] H_SEND    = 2'd1;
    localparam [1:0] H_RELEASE = 2'd2;
    localparam [1:0] H_ACTIVE  = 2'd3;
    localparam [3:0] U_IDLE    = 4'd0;
    localparam [3:0] U_CHECK   = 4'd1;
    localparam [3:0] U_COUNT   = 4'd2;
    localparam [3:0] U_INDEX   = 4'd3;
    localparam [3:0] U_ADDR    = 4'd4;
    localparam [3:0] U_APPLY   = 4'd5;
    localparam [3:0] U_SEND    = 4'd6;
    localparam [3:0] U_ACK     = 4'd7;
    localparam [3:0] U_RELEASE = 4'd8;
    localparam [3:0] U_RUN     = 4'd9;
    localparam [3:0] U_DRAIN   = 4'd10;
    localparam [3:0] U_DONE    = 4'd11;
    localparam [3:0] U_ERROR   = 4'd12;
    localparam [3:0] U_FIRST   = 4'd13;
    localparam [3:0] U_LAST    = 4'd14;

    //--------------状态机信号--------------//
    reg [1:0] host_state, host_next; // 主机配置发送和完成确认的当前状态；主机状态的组合下一状态
    reg [3:0] ui_state, ui_next; // DDR 几何计算和武装控制的当前状态；DDR 控制的组合下一状态

    //--------------配置握手信号--------------//
    reg  [95:0] host_payload; // START 原子锁定完整模式、延迟及长度
    reg         host_send; // 保持直到 UI 域确认配置已收到
    wire        host_received; // UI 域返回的源握手确认
    wire [95:0] ui_payload; // 主机参数的稳定跨域结果
    wire        ui_payload_valid; // 主机配置已到达 UI 域的单拍指示
    reg         run_host; // START 置位、STOP 清零的运行电平
    wire        run_ui; // 主机运行电平经两级同步后的结果
    reg         busy_host_o; // 主机忙状态寄存器
    reg         done_toggle_ui; // 每次排空结束翻转一次，避免跨域丢脉冲
    wire        done_toggle_host; // 排空完成标记同步至主机域
    reg         done_at_start_host; // START 时记录的完成标记，用于识别本轮结束
    reg  [97:0] adc_payload_ui; // 模式、环容量、延迟及长度，ADC握手期间不变
    reg         adc_send_ui; // ADC 参数发送握手保持电平
    wire        adc_received_ui; // ADC 域已接收完整载荷的确认
    wire [97:0] adc_payload; // ADC 域稳定配置载荷
    wire        adc_payload_valid; // XPM 内部确认模式的接收指示，运行准入由确认返回控制
    reg         run_adc_ui; // 完成 ADC 配置确认后生成的运行电平

    //--------------运行时几何--------------//
    reg  [31:0] requested_samples_ui; // 待提交的主机窗口点数
    reg  [31:0] requested_delay_ui; // 待提交的主机触发延迟
    reg         requested_raw_adc_ui; // 待提交格式，不能独立于长度跨域
    reg         raw_adc_ui_o; // 最近成功提交的格式，STOP后仍用于解释DDR旧帧
    reg  [31:0] requested_mode_ui; // 高位参与非法模式校验，不能先截断
    reg  [31:0] committed_mode_ui; // 快照只读取已提交模式
    reg  [31:0] committed_delay_ui; // 与全部几何同一边沿生效
    wire        layout_change_ui; // 改D也必须消费旧帧
    wire        cursors_equal_ui; // 新工程比较完整64位，不能只看低位
    wire        commit_safe_ui; // 计算期间到来的故障也能阻止提交
    wire [31:0] requested_raw_bytes_ui; // 原始数据按32字节拍向上对齐
    wire [31:0] requested_stride_ui; // 当前模式的DDR槽跨度
    wire [31:0] requested_polar_bytes_ui; // 四倍抽取幅相的32字节对齐跨度
    reg  [31:0] samples_ui_o; // 当前已提交窗口点数
    reg  [31:0] slot_bytes_ui_o; // 当前已提交槽跨度
    reg  [31:0] slot_count_ui_o; // 当前已提交完整槽数
    reg  [31:0] first_addr_ui_o; // 下一帧起点寄存器
    reg  [31:0] last_addr_ui_o; // 环尾槽起点寄存器
    reg         config_error_ui_o; // 配置拒绝锁存位
    reg  [4:0]  drain_settle_ui; // 等待运行撤销穿过 ADC 往返同步的保护计数

    // 64位累计游标只用于改配置时定位，兼容公开32位游标回卷。
    reg  [31:0] produced_previous_ui; // 上一周期低32位游标，用于检测回卷
    reg  [31:0] produced_high_ui; // 累计帧数的高32位，仅配置计算使用
    wire [63:0] produced_extended_ui; // 完整64位累计帧数，用于取模定位

    // 迭代无符号除法，每拍一位；避免把运行时除法放在250MHz组合路径。
    reg  [63:0] div_shift_ui; // 除法被除数移位寄存器，每周期处理最高位
    reg  [31:0] div_denominator_ui; // 当前除数，先槽跨度后环槽数
    reg  [31:0] div_remainder_ui; // 迭代除法的当前余数
    reg  [31:0] div_quotient_ui; // 除法商的低32位，槽容量计算只需32位
    reg  [5:0]  div_index_ui; // 当前算术步骤剩余的比特索引
    wire [32:0] div_trial_ui; // 余数左移并引入下一被除数位
    wire        div_subtract_ui; // 试探余数不小于除数时执行减法
    wire [31:0] div_remainder_next; // 本周期比较减法得到的新余数
    wire [31:0] div_quotient_next; // 左移商并追加本周期商位
    reg  [31:0] computed_count_ui; // 尚未发布的环槽数计算结果
    reg  [31:0] computed_stride_ui; // 尚未发布的窗口字节跨度
    reg  [31:0] computed_first_ui; // 按累计帧数取模计算的起始槽地址
    reg  [31:0] computed_last_ui; // 按环槽数计算的末槽地址
    reg  [31:0] mul_term_ui; // 移位加法的当前被乘项
    reg  [31:0] mul_factor_ui; // 逐位右移的乘数
    reg  [31:0] mul_sum_ui; // 已累计的地址偏移
    wire [31:0] mul_next_ui; // 根据乘数最低位选择相加或保持

    // 状态位单独同步，仅作状态快照；配置数据使用上面的完整握手。
    wire        data_empty_ui; // 全部已发布数据均已消费且链路空闲
    wire [15:0] status_bits_ui; // 需要同步到主机的独立状态位
    wire [15:0] status_bits_host; // 独立状态位的主机域快照，非原子多位数据

    //-------------其他信号连线-------------//
    assign session_delay         = committed_delay_ui;
    assign mode_ui               = committed_mode_ui;
    assign mode_adc              = adc_payload[97:96];
    assign session_stopped       = ui_state == U_IDLE;
    assign produced_extended_ui = EXTENDED_CONFIG ? produced_total_ui : {produced_high_ui, produced_ui};
    assign cursors_equal_ui     = EXTENDED_CONFIG ? (produced_total_ui == consumed_total_ui) :
                                                   (produced_ui == consumed_ui);
    assign layout_change_ui     = (requested_samples_ui != samples_ui_o) ||
                                  (requested_mode_ui != committed_mode_ui) ||
                                  (requested_delay_ui != committed_delay_ui);
    // 环满允许STOP后重新武装；其它故障必须通过硬件复位恢复。
    assign commit_safe_ui       = idle_ui && ready_ui && !(fault_status_ui & 8'hf7) &&
                                  (!layout_change_ui || cursors_equal_ui);
    assign div_trial_ui         = {div_remainder_ui, div_shift_ui[63]};
    assign div_subtract_ui      = div_trial_ui >= {1'b0, div_denominator_ui};
    assign div_remainder_next   = div_subtract_ui ?
                                  (div_trial_ui - {1'b0, div_denominator_ui}) : div_trial_ui[31:0];
    assign div_quotient_next    = {div_quotient_ui[30:0], div_subtract_ui};
    assign mul_next_ui          = mul_factor_ui[0] ? mul_sum_ui + mul_term_ui : mul_sum_ui;
    assign data_empty_ui        = idle_ui && cursors_equal_ui;
    assign requested_raw_bytes_ui = ((requested_samples_ui + 32'd15) >> 4) << 5;
    assign requested_polar_bytes_ui = ((requested_samples_ui + 32'd31) >> 5) << 5;
    assign requested_stride_ui = (requested_mode_ui == 2) ? (requested_samples_ui << 2) :
                                  (requested_raw_adc_ui ? requested_raw_bytes_ui : requested_polar_bytes_ui);
    assign status_bits_ui      = {2'd0, raw_adc_ui_o, fault_status_ui, config_busy_ui,
                                  config_error_ui_o, overrun_ui, armed_ui, ready_ui};

    //-------------输出信号连线-------------//
    assign busy_host           = busy_host_o;
    assign status_host         = {15'd0, status_bits_host, busy_host_o};
    assign cfg_apply_ui        = ui_state == U_APPLY;
    assign samples_ui          = samples_ui_o;
    assign slot_bytes_ui       = slot_bytes_ui_o;
    assign slot_count_ui       = slot_count_ui_o;
    assign first_addr_ui       = first_addr_ui_o;
    assign last_addr_ui        = last_addr_ui_o;
    assign config_error_ui     = config_error_ui_o;
    assign config_busy_ui      = (ui_state != U_IDLE) && (ui_state != U_RUN) &&
                                 (ui_state != U_DRAIN) && (ui_state != U_ERROR);
    assign samples_adc         = adc_payload[31:0];
    assign delay_adc           = adc_payload[63:32];
    assign slot_count_adc      = adc_payload[95:64];
    assign raw_adc_ui          = raw_adc_ui_o;
    assign raw_adc_adc         = |adc_payload[97:96];

    //--------------主机状态机--------------//
    always @(posedge host_clk) begin
        if (!host_rstn) begin
            host_state <= H_IDLE;
        end else begin
            host_state <= host_next;
        end
    end

    // 收齐配置和运行完成确认后，才接受下一次 START。
    always @(*) begin
        host_next = host_state;
        case (host_state)
            H_IDLE: begin
                if (start_command && !stop_command) host_next = H_SEND;
            end
            H_SEND: begin
                if (host_received) host_next = H_RELEASE;
            end
            H_RELEASE: begin
                if (!host_received) host_next = H_ACTIVE;
            end
            H_ACTIVE: begin
                if (done_toggle_host != done_at_start_host) host_next = H_IDLE;
            end
            default: host_next = H_IDLE;
        endcase
    end

    // STOP 不等配置握手结束；运行电平独立送达 UI 域以取消尚未开始的窗口。
    always @(posedge host_clk) begin
        if (!host_rstn) begin
            host_payload       <= 96'd0;
            host_send          <= 1'b0;
            run_host           <= 1'b0;
            busy_host_o        <= 1'b0;
            done_at_start_host <= 1'b0;
        end else begin
            if (stop_command) run_host <= 1'b0;
            case (host_state)
                H_IDLE: begin
                    if (start_command && !stop_command) begin
                        host_payload       <= {(EXTENDED_CONFIG ? cfg_mode_host : {31'd0, cfg_raw_adc_host}),
                                               cfg_delay_host, cfg_samples_host};
                        host_send          <= 1'b1;
                        run_host           <= 1'b1;
                        busy_host_o        <= 1'b1;
                        done_at_start_host <= done_toggle_host;
                    end
                end
                H_SEND: begin
                    if (host_received) host_send <= 1'b0;
                end
                H_RELEASE: begin
                end
                H_ACTIVE: begin
                    if (done_toggle_host != done_at_start_host) busy_host_o <= 1'b0;
                end
                default: begin
                    host_send   <= 1'b0;
                    run_host    <= 1'b0;
                    busy_host_o <= 1'b0;
                end
            endcase
        end
    end

    //--------------UI 状态机--------------//
    always @(posedge ui_clk) begin
        if (!ui_rstn) begin
            ui_state <= U_IDLE;
        end else begin
            ui_state <= ui_next;
        end
    end

    // 配置拒绝保持到 STOP，主机可以读到明确错误而不是误认为已武装。
    always @(*) begin
        ui_next = ui_state;
        case (ui_state)
            U_IDLE: begin
                if (ui_payload_valid) ui_next = U_CHECK;
            end
            U_CHECK: begin
                if (!commit_safe_ui || requested_mode_ui > 2 || requested_samples_ui < 8 ||
                    requested_samples_ui > 251200 || requested_samples_ui[2:0] != 0 ||
                    (requested_stride_ui > DATA_BYTES)) begin
                    ui_next = U_ERROR;
                end else begin
                    ui_next = U_COUNT;
                end
            end
            U_COUNT: begin
                if (div_index_ui == 0) ui_next = U_INDEX;
            end
            U_INDEX: begin
                if (div_index_ui == 0) ui_next = U_FIRST;
            end
            U_FIRST: begin
                if (div_index_ui == 0) ui_next = U_LAST;
            end
            U_LAST: begin
                if (div_index_ui == 0) ui_next = U_ADDR;
            end
            U_ADDR:    ui_next = commit_safe_ui ? U_APPLY : U_ERROR;
            U_APPLY:   ui_next = U_SEND;
            U_SEND:    ui_next = U_ACK;
            U_ACK: begin
                if (adc_received_ui) ui_next = U_RELEASE;
            end
            U_RELEASE: begin
                if (!adc_received_ui) ui_next = U_RUN;
            end
            U_RUN: begin
                if (!run_ui || !ready_ui) ui_next = U_DRAIN;
            end
            U_DRAIN: begin
                if (drain_settle_ui == 31 && idle_ui) ui_next = U_DONE;
            end
            U_DONE: begin
                if (!ui_payload_valid) ui_next = U_IDLE;
            end
            U_ERROR: begin
                if (!run_ui) ui_next = U_DRAIN;
            end
            default: ui_next = U_ERROR;
        endcase
    end

    //-------------UI 状态任务--------------//
    always @(posedge ui_clk) begin
        if (!ui_rstn) begin
            requested_samples_ui <= DEFAULT_SAMPLES;
            requested_delay_ui   <= 32'd0;
            requested_raw_adc_ui <= 1'b0;
            requested_mode_ui    <= 32'd0;
            committed_mode_ui    <= 32'd0;
            committed_delay_ui   <= 32'd0;
            raw_adc_ui_o         <= 1'b0;
            samples_ui_o         <= DEFAULT_SAMPLES;
            slot_bytes_ui_o      <= ((DEFAULT_SAMPLES + 31) / 32) * 32;
            slot_count_ui_o      <= DATA_BYTES / (((DEFAULT_SAMPLES + 31) / 32) * 32);
            first_addr_ui_o      <= DATA_BASE;
            last_addr_ui_o       <= DATA_BASE + (DATA_BYTES / (((DEFAULT_SAMPLES + 31) / 32) * 32) - 1) * (((DEFAULT_SAMPLES + 31) / 32) * 32);
            config_error_ui_o    <= 1'b0;
            adc_payload_ui       <= 98'd0;
            adc_send_ui          <= 1'b0;
            run_adc_ui           <= 1'b0;
            done_toggle_ui       <= 1'b0;
            drain_settle_ui      <= 5'd0;
            div_shift_ui         <= 64'd0;
            div_denominator_ui   <= 32'd1;
            div_remainder_ui     <= 32'd0;
            div_quotient_ui      <= 32'd0;
            div_index_ui         <= 6'd0;
            computed_count_ui    <= 32'd0;
            computed_stride_ui   <= 32'd0;
            computed_first_ui    <= DATA_BASE;
            computed_last_ui     <= DATA_BASE;
            mul_term_ui          <= 32'd0;
            mul_factor_ui        <= 32'd0;
            mul_sum_ui           <= 32'd0;
        end else begin
            case (ui_state)
                U_IDLE: begin
                    run_adc_ui      <= 1'b0;
                    drain_settle_ui <= 5'd0;
                    if (ui_payload_valid) begin
                        requested_samples_ui <= ui_payload[31:0];
                        requested_delay_ui   <= ui_payload[63:32];
                        requested_mode_ui    <= ui_payload[95:64];
                        requested_raw_adc_ui <= |ui_payload[95:64];
                        config_error_ui_o    <= 1'b0;
                    end
                end
                U_CHECK: begin
                    if (ui_next == U_ERROR) begin
                        config_error_ui_o <= 1'b1;
                    end else begin
                        computed_stride_ui <= requested_stride_ui;
                        div_denominator_ui <= requested_stride_ui;
                        div_shift_ui       <= {DATA_BYTES, 32'd0};
                        div_remainder_ui   <= 32'd0;
                        div_quotient_ui    <= 32'd0;
                        div_index_ui       <= 6'd31;
                    end
                end
                U_COUNT: begin
                    if (div_index_ui == 0) begin
                        computed_count_ui  <= div_quotient_next;
                        div_denominator_ui <= div_quotient_next;
                        div_shift_ui       <= produced_extended_ui;
                        div_remainder_ui   <= 32'd0;
                        div_quotient_ui    <= 32'd0;
                        div_index_ui       <= 6'd63;
                    end else begin
                        div_shift_ui       <= div_shift_ui << 1;
                        div_remainder_ui   <= div_remainder_next;
                        div_quotient_ui    <= div_quotient_next;
                        div_index_ui       <= div_index_ui - 1'b1;
                    end
                end
                U_INDEX: begin
                    div_shift_ui       <= div_shift_ui << 1;
                    div_remainder_ui   <= div_remainder_next;
                    div_index_ui       <= div_index_ui - 1'b1;
                    if (div_index_ui == 0) begin
                        mul_factor_ui <= div_remainder_next;
                        mul_term_ui   <= computed_stride_ui;
                        mul_sum_ui    <= 32'd0;
                        div_index_ui  <= 6'd31;
                    end
                end
                // 地址乘法也按位迭代，仅配置时运行，数据采集路径没有除法或乘法。
                U_FIRST: begin
                    if (div_index_ui == 0) begin
                        computed_first_ui <= mul_next_ui;
                        mul_factor_ui     <= computed_count_ui - 1'b1;
                        mul_term_ui       <= computed_stride_ui;
                        mul_sum_ui        <= 32'd0;
                        div_index_ui      <= 6'd31;
                    end else begin
                        mul_sum_ui   <= mul_next_ui;
                        mul_factor_ui<= mul_factor_ui >> 1;
                        mul_term_ui  <= mul_term_ui << 1;
                        div_index_ui <= div_index_ui - 1'b1;
                    end
                end
                U_LAST: begin
                    if (div_index_ui == 0) begin
                        computed_last_ui <= mul_next_ui;
                    end else begin
                        mul_sum_ui    <= mul_next_ui;
                        mul_factor_ui <= mul_factor_ui >> 1;
                        mul_term_ui   <= mul_term_ui << 1;
                        div_index_ui  <= div_index_ui - 1'b1;
                    end
                end
                U_ADDR: begin
                    // 唯一配置提交边沿：同拍快照看到完整旧组，下一拍看到完整新组。
                    if (commit_safe_ui) begin
                        samples_ui_o       <= requested_samples_ui;
                        raw_adc_ui_o       <= requested_raw_adc_ui;
                        committed_mode_ui  <= requested_mode_ui;
                        committed_delay_ui <= requested_delay_ui;
                        slot_bytes_ui_o    <= computed_stride_ui;
                        slot_count_ui_o    <= computed_count_ui;
                        first_addr_ui_o    <= DATA_BASE + computed_first_ui;
                        last_addr_ui_o     <= DATA_BASE + computed_last_ui;
                        adc_payload_ui    <= {requested_mode_ui[1:0], computed_count_ui,
                                              requested_delay_ui, requested_samples_ui};
                    end else begin
                        config_error_ui_o <= 1'b1;
                    end
                end
                U_APPLY: begin
                    // DDR写入器在此拍读取上一边沿已完整提交的几何。
                end
                U_SEND: begin
                    adc_send_ui <= 1'b1;
                end
                U_ACK: begin
                    if (adc_received_ui) adc_send_ui <= 1'b0;
                end
                U_RELEASE: begin
                    if (!adc_received_ui) run_adc_ui <= run_ui && ready_ui;
                end
                U_RUN: begin
                    if (!run_ui || !ready_ui) begin
                        run_adc_ui      <= 1'b0;
                        drain_settle_ui <= 5'd0;
                    end
                end
                U_DRAIN: begin
                    run_adc_ui <= 1'b0;
                    if (drain_settle_ui != 31) drain_settle_ui <= drain_settle_ui + 1'b1;
                end
                U_DONE: begin
                    // 本状态可等待载荷撤销，只在实际离开时翻转一次完成标志。
                    if (!ui_payload_valid) done_toggle_ui <= ~done_toggle_ui;
                end
                U_ERROR: begin
                    run_adc_ui <= 1'b0;
                end
                default: begin
                    config_error_ui_o <= 1'b1;
                    run_adc_ui        <= 1'b0;
                end
            endcase
        end
    end

    // 主机公开32位游标保持兼容，内部扩展保证跨回卷后配置仍定位到正确环槽。
    always @(posedge ui_clk) begin
        if (!ui_rstn) begin
            produced_previous_ui <= 32'd0;
            produced_high_ui     <= 32'd0;
        end else begin
            produced_previous_ui <= produced_ui;
            if (produced_ui < produced_previous_ui) produced_high_ui <= produced_high_ui + 1'b1;
        end
    end

    //------------跨时钟模块例化------------//
    xpm_cdc_handshake #(
        .WIDTH                    (96                                ),
        .DEST_EXT_HSK             (0                                 ),
        .DEST_SYNC_FF             (2                                 ),
        .SRC_SYNC_FF              (2                                 )
    ) u_host_config_cdc (
        .src_clk                  (host_clk                          ),
        .src_in                   (host_payload                      ),
        .src_send                 (host_send                         ),
        .src_rcv                  (host_received                     ),
        .dest_clk                 (ui_clk                            ),
        .dest_out                 (ui_payload                        ),
        .dest_req                 (ui_payload_valid                  ),
        .dest_ack                 (1'b0                              )
    );
    xpm_cdc_handshake #(
        .WIDTH                    (98                                ),
        .DEST_EXT_HSK             (0                                 ),
        .DEST_SYNC_FF             (2                                 ),
        .SRC_SYNC_FF              (2                                 )
    ) u_adc_config_cdc (
        .src_clk                  (ui_clk                            ),
        .src_in                   (adc_payload_ui                    ),
        .src_send                 (adc_send_ui                       ),
        .src_rcv                  (adc_received_ui                   ),
        .dest_clk                 (clk_adc                           ),
        .dest_out                 (adc_payload                       ),
        .dest_req                 (adc_payload_valid                 ),
        .dest_ack                 (1'b0                              )
    );
    xpm_cdc_single #(
        .DEST_SYNC_FF             (2                                 ),
        .INIT_SYNC_FF             (1                                 ),
        .SRC_INPUT_REG            (0                                 )
    ) u_run_cdc (
        .src_clk                  (host_clk                          ),
        .src_in                   (run_host                          ),
        .dest_clk                 (ui_clk                            ),
        .dest_out                 (run_ui                            )
    );
    xpm_cdc_single #(
        .DEST_SYNC_FF             (2                                 ),
        .INIT_SYNC_FF             (1                                 ),
        .SRC_INPUT_REG            (0                                 )
    ) u_enable_cdc (
        .src_clk                  (ui_clk                            ),
        .src_in                   (run_adc_ui                        ),
        .dest_clk                 (clk_adc                           ),
        .dest_out                 (enable_adc                        )
    );
    xpm_cdc_single #(
        .DEST_SYNC_FF             (2                                 ),
        .INIT_SYNC_FF             (1                                 ),
        .SRC_INPUT_REG            (0                                 )
    ) u_done_cdc (
        .src_clk                  (ui_clk                            ),
        .src_in                   (done_toggle_ui                    ),
        .dest_clk                 (host_clk                          ),
        .dest_out                 (done_toggle_host                  )
    );
    xpm_cdc_single #(
        .DEST_SYNC_FF             (2                                 ),
        .INIT_SYNC_FF             (1                                 ),
        .SRC_INPUT_REG            (1                                 ) // UI 状态先寄存，阻止组合毛刺进入跨域同步器
    ) u_ready_cdc (
        .src_clk                  (ui_clk                            ),
        .src_in                   (ready_ui                          ),
        .dest_clk                 (host_clk                          ),
        .dest_out                 (ready_host                        )
    );
    xpm_cdc_single #(
        .DEST_SYNC_FF             (2                                 ),
        .INIT_SYNC_FF             (1                                 ),
        .SRC_INPUT_REG            (1                                 ) // 空闲/游标相等比较先在 UI 域寄存
    ) u_empty_cdc (
        .src_clk                  (ui_clk                            ),
        .src_in                   (data_empty_ui                     ),
        .dest_clk                 (host_clk                          ),
        .dest_out                 (empty_host                        )
    );
    xpm_cdc_array_single #(
        .WIDTH                    (16                                ),
        .DEST_SYNC_FF             (2                                 ),
        .INIT_SYNC_FF             (1                                 ),
        .SRC_INPUT_REG            (1                                 ) // 包含状态译码的独立标志位先在 UI 域寄存
    ) u_status_cdc (
        .src_clk                  (ui_clk                            ),
        .src_in                   (status_bits_ui                    ),
        .dest_clk                 (host_clk                          ),
        .dest_out                 (status_bits_host                  )
    );
endmodule
