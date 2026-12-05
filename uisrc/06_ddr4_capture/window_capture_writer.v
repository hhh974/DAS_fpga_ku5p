`timescale 1ns / 1ps

////////////////////////////////////English///////////////////////////////////////
// Company:         User project; owner unspecified
// Engineer:        AI-assisted RTL refactor
// Create Date:     2026/11/20
// Design Name:     window_capture_writer
// Module Name:     window_capture_writer
// Description:     External-edge window capture, dense ring reservation and complete-window draining.
// Simulations:     See the accompanying verification report.
// Referrences:     spec/window_capture_writer_spec.md
// Dependencies:    xpm_cdc_handshake, fifo_256x512, fdma_frame_wr
// Version:         V1.1
// Revision Date:   2026/11/20
// History:
// Time             Version     Revised by        Contents
// 2026/11/20       V1.0        AI-assisted       Separate cursor state and handshake tasks.
// 2026/11/20       V1.1        AI-assisted       Align interfaces and document capture boundaries.
///////////////////////////////////Chinese////////////////////////////////////////
// 版权归属:        用户工程，权利人未指定
// 开发人员:        AI 辅助整理
// 创建日期:        2026年11月20日
// 设计名称:        window_capture_writer
// 模块名称:        window_capture_writer
// 模块说明:        外部同步沿窗口、触发延迟、紧密环槽及跨时钟 FIFO；STOP 保留已开始的完整窗口。
// 仿真工程:        具体检查范围与结果见随附验证报告。
// 参考资料:        spec/window_capture_writer_spec.md
// 依赖文件:        xpm_cdc_handshake、fifo_256x512、fdma_frame_wr
// 当前版本:        V1.1
// 修订日期:        2026年11月20日
// 修订历史:
// 时间             版本        修订人            修订内容
// 2026年11月20日   V1.0        AI 辅助           分离消费游标握手状态与任务
// 2026年11月20日   V1.1        AI 辅助           对齐端口和例化，说明准入、打包及排空时序

module window_capture_writer #(
    parameter   integer   FRAME_BEATS  = 157           , // 默认10us幅相窗口的256 bit拍数
    parameter   integer   SLOT_BYTES   = 5024          , // 默认1250点幅相，末拍补齐32字节
    parameter   integer   N_FRAMES     = 427236        , // 默认幅相布局的环形数据槽数量
    parameter   [31:0]    FRAME_BASE   = 32'h0010_0000 , // 第一个数据槽的字节地址
    parameter   integer   STALL_CYCLES = 333250         // 写事务连续无进展周期上限
) (
    // ADC 域时钟、同步复位与幅相样点。
    input                                        clk_adc                     , // 相邻两个幅相样点的处理时钟
    input                                        rstn_adc                    , // ADC 域低有效同步复位
    input                                        enable                      , // 武装电平；撤销后完成已开始的窗口
    input                                        sync_fpga                   , // J8 异步同步脉冲，识别上升沿
    input        [31:0]                          cfg_samples_adc             , // 当前运行固定的窗口样点数
    input        [31:0]                          cfg_delay_adc               , // 同步沿之后增加的4ns延迟周期数
    input        [31:0]                          cfg_slot_count_adc          , // 当前紧密环容量
    input                                        valid                       , // 本拍相邻两个幅相样点同时有效
    input        [ 15:0]                         mag0                        , // 第一路幅度
    input        [ 15:0]                         ph0                         , // 第一路相位
    input        [ 15:0]                         mag1                        , // 第二路幅度
    input        [ 15:0]                         ph1                         , // 第二路相位

    // DDR UI 域时钟、同步复位与已确认的累计消费游标。
    input                                        ui_clk                      , // FIFO 读端及 FDMA 写入时钟
    input                                        ui_rstn                     , // UI 域低有效同步复位
    input                                        cfg_apply_ui                , // 排空后提交写端运行时几何
    input        [31:0]                          cfg_samples_ui              , // 窗口样点数，按8点对齐
    input        [31:0]                          cfg_slot_bytes_ui           , // 一个窗口的字节数
    input        [31:0]                          cfg_first_addr_ui           , // 累计帧游标所对应的下一个写地址
    input        [31:0]                          cfg_last_addr_ui            , // 当前环最后一槽的起始地址
    input        [ 31:0]                         consumed_blocks_ui          , // 主机已消费块数，允许一次前进多个块

    // FDMA 写端口；地址与长度在一个事务内保持。
    output       [ 31:0]                         fdma_waddr                  , // 当前环形槽起始字节地址
    output                                       fdma_wareq                  , // 持续请求，等待 busy 接单
    output       [ 15:0]                         fdma_wsize                  , // 本块长度，单位为 256 bit 拍
    input                                        fdma_wbusy                  , // 写事务在途，拉低表示应答结束
    output       [255:0]                         fdma_wdata                  , // 当前发送数据拍
    output                                       fdma_wvalid                 , // 当前拍有效，与 ready 同高才传输
    input                                        fdma_wready                 , // FDMA 本拍接受数据

    // UI 域状态；累计块数仅统计完整且正常完成的写事务。
    output       [ 31:0]                         st_frame_wr_cnt             , // 已写完并允许发布的累计块数
    output                                       st_fifo_overflow            , // FIFO 溢出故障，锁存后同步到 UI 域
    output                                       st_sample_gap               , // 块内源样点缺拍故障，锁存到复位
    output                                       st_capture_active           , // ADC 块采集进行中，同步到 UI 域
    output                                       st_write_timeout            , // 底层写事务无进展超时
    output                                       st_ring_full                , // 环满锁存，需显式停启并已有空槽才能恢复
    output                                       st_idle                     , // 整链连续四个 UI 周期确认空闲
    output                                       st_armed                    , // 当前可以接受新的外部同步沿
    output                                       st_trigger_overrun          , // 窗口/延迟阶段出现额外同步沿
    output       [  1:0]                         st_writer_state             , // 底层写入状态，保留原有调试编码
    input                                        cfg_raw_adc_adc             , // START握手提交的模式，整个采集段保持
    input                                        raw_adc_valid               , // JESD解包后的有效标志，与原始样点同拍
    input        [ 13:0]                         raw_adc_sample0             , // CHA较早的14位补码样点
    input        [ 13:0]                         raw_adc_sample1             , // CHA紧随其后的14位补码样点
    input                                        session_pause               , // 停止消费游标的新跨域发送
    output                                       cursor_idle                 , // 上一次消费握手已完整结束
    output       [63:0]                           produced_total              , // 完整提交计数
    input                                        cfg_raw_xy_adc              , // 双偏振交织模式，覆盖单路选择
    input        [13:0]                          raw_adc_y_sample0           , // CHB较早样点
    input        [13:0]                          raw_adc_y_sample1           , // CHB紧随样点
    input        [ 7:0]                          raw_adc_error               , // 与CHA/CHB解包对齐的字节错误
    input                                        fdma_werror                 , // 当前数据事务写应答错误
    output                                       st_write_error              , // 写应答错误锁存
    output       [ 9:0]                          st_fifo_highwater             // UI域最近一次握手冻结的高水位
);

    //-------------配置参数区域-------------//
    // 输入始终每拍相邻两点；窗口长度继续按500 MS/s源时间网格计数。
    localparam  integer   PAIRS_PER_BLOCK     = FRAME_BEATS * 4; // 一个固定块包含的样点对数量
    localparam  integer   PAIR_COUNTER_WIDTH  = 17; // 块内索引位宽

    //-------------状态参数区域-------------//
    // 消费游标使用稳定载荷握手跨域，不能当作单步 Gray 计数器。
    localparam  [1:0]     CURSOR_SEND         = 2'd0; // 锁定最新游标并发起发送
    localparam  [1:0]     CURSOR_WAIT_ACK     = 2'd1; // 保持载荷，等待接收确认
    localparam  [1:0]     CURSOR_WAIT_RELEASE = 2'd2; // 撤销发送，等待确认撤销

    //------------模块实例化信号------------//
    // 双时钟 FWFT FIFO 的状态与数据。
    wire                                fifo_full                 ; // ADC 写端 FIFO 已满
    wire                                fifo_empty                ; // UI 读端 FIFO 为空
    wire                                fifo_wr_rst_busy          ; // ADC 写端仍在复位恢复
    wire                                fifo_rd_rst_busy          ; // UI 读端仍在复位恢复
    wire      [255:0]                   fifo_read_data            ; // FIFO 当前队首数据
    wire                                fifo_read_en              ; // 写入器实际接收真实数据时弹出
    wire                                fifo_write_en             ; // 待入队数据被 FIFO 接收的使能
    wire      [ 8:0]                    fifo_write_count          ; // IP仅允许9位；满容量由full单独补足
    wire      [ 8:0]                    fifo_read_count           ; // FIFO读域可见数量
    wire      [ 9:0]                    fifo_observed_count       ; // 512拍满容量不会因9位计数而回卷
    assign fifo_observed_count = fifo_full ? 10'd512 : {1'b0, fifo_write_count};
    reg       [ 9:0]                    fifo_highwater_adc        ; // INIT或基础复位清零
    reg                                fifo_written_adc          ; // 排除FIFO复位时full安全电平
    reg       [ 9:0]                    highwater_payload_adc     ; // 握手期间保持
    reg                                highwater_send_adc        ; // 发送和撤销完整握手
    wire                               highwater_received_adc    ; // UI确认
    wire                               highwater_valid_ui        ; // UI观测值更新
    wire      [ 9:0]                    highwater_value_ui        ; // 冻结的写域高水位
    wire                               telemetry_pause_adc       ; // INIT先阻止新的统计快照
    wire                               telemetry_idle_ui         ; // 确认统计握手已完整结束
    (* mark_debug = "true" *) reg [9:0] fifo_highwater_ui; // UI ILA观测口
    assign st_fifo_highwater = fifo_highwater_ui;

    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            fifo_highwater_adc    <= 0;
            fifo_written_adc      <= 0;
            highwater_payload_adc <= 0;
            highwater_send_adc    <= 0;
        end else begin
            if (fifo_write_en) fifo_written_adc <= 1;
            if (fifo_written_adc && !fifo_wr_rst_busy && fifo_observed_count > fifo_highwater_adc)
                fifo_highwater_adc <= fifo_observed_count;
            if (!highwater_send_adc && !highwater_received_adc && !telemetry_pause_adc) begin
                highwater_payload_adc <= fifo_highwater_adc;
                highwater_send_adc    <= 1;
            end else if (highwater_received_adc) begin
                highwater_send_adc <= 0;
            end
        end
    end
    always @(posedge ui_clk) begin
        if (!ui_rstn) fifo_highwater_ui <= 0;
        else if (highwater_valid_ui) fifo_highwater_ui <= highwater_value_ui;
    end

    // 消费游标跨域握手的两侧反馈。
    wire                                cursor_received_ui        ; // 源端收到目的域确认
    wire      [31:0]                    cursor_value_adc          ; // ADC 域接收到的稳定多位游标
    wire                                cursor_valid_adc          ; // ADC 域接收载荷的有效指示

    //---------------计数信号---------------//
    // 累计游标正常停启不清零，只有复位清除。
    reg       [PAIR_COUNTER_WIDTH-1:0]  pair_index_adc            ; // 当前块内样点对的零基索引
    reg       [31:0]                    started_blocks_adc        ; // 已预留环槽的累计块数
    reg       [31:0]                    consumed_blocks_adc       ; // 已跨域确认的累计消费块数
    reg       [3:0]                     idle_confirm_ui           ; // 整链连续空闲的四拍确认移位寄存器

    //--------------状态机信号--------------//
    // UI 域消费游标握手状态，保留原 0/1/2 编码。
    reg       [1:0]                     cursor_state_ui           ; // 当前握手阶段
    reg       [1:0]                     cursor_state_ui_next      ; // 组合计算的下一握手阶段

    //--------------寄存器信号--------------//
    // ADC 域采集进度和四对样点打包。
    wire                                capture_running_adc       ; // 当前固定块正在接收样点
    reg                                 enable_prev_adc           ; // 上一拍运行请求，用于环满后显式重启
    reg                                 fifo_overflow_adc         ; // 待入队数据遇满的锁存故障
    reg                                 sample_gap_adc            ; // 块内 valid 缺拍的锁存故障
    reg                                 ring_full_adc             ; // 新块无可用环槽的锁存状态
    reg       [191:0]                   pack_shift_adc            ; // 保存当前抽取点对之前的三对幅相数据
    reg       [ 31:0]                   polar_first_adc           ; // 抽取点对中较早的幅相样点
    reg       [ 63:0]                   polar_pair_adc            ; // 已组成的两个抽取样点，较早点在低位
    reg       [223:0]                   raw_shift_adc             ; // 原始模式保存前七对16位样点
    wire      [ 31:0]                   raw_pair_adc              ; // 两个14位补码符号扩展到16位，较早样点在低位
    wire                                selected_valid_adc        ; // 只检查所选数据源的有效性
    wire                                raw_xy_adc                ; // 明确选择双路RAW
    wire      [63:0]                    raw_xy_pair_adc           ; // 低位先X0/Y0，再X1/Y1
    reg       [191:0]                   raw_xy_shift_adc          ; // 当前拍之前三组双样点
    reg       [255:0]                   packed_beat_adc           ; // 已合成的完整 256 bit 数据拍
    reg                                 packed_beat_pending_adc   ; // 上一拍完成组包，等待本拍写 FIFO

    // 游标载荷从发送发起到握手结束保持，不跟随输入游标跳变。
    reg       [31:0]                    cursor_payload_ui         ; // 已锁定的源端消费游标
    reg                                 cursor_send_ui            ; // XPM 握手源端发送请求

    // 两个时钟域的空闲来源。
    reg                                 fifo_read_ready_ui        ; // FIFO 读端已退出复位
    reg                                 source_busy_adc           ; // ADC 端仍可能产生待写数据

    //---------------标志信号---------------//
    // 保留所有 ASYNC_REG 属性、同步级数以及复位初值。
    (* ASYNC_REG = "TRUE" *) reg       [1:0]     fifo_read_ready_adc_sync  ; // UI 读端可用电平同步至 ADC 域
    (* ASYNC_REG = "TRUE" *) reg       [1:0]     write_timeout_adc_sync    ; // 写超时同步至 ADC 域，停止采样准入
    (* ASYNC_REG = "TRUE" *) reg       [1:0]     write_error_adc_sync      ; // 写应答错误独立同步，避免首级前出现组合门
    (* ASYNC_REG = "TRUE" *) reg       [1:0]     fifo_overflow_ui_sync     ; // FIFO 溢出同步至 UI 域
    (* ASYNC_REG = "TRUE" *) reg       [1:0]     sample_gap_ui_sync        ; // 源缺拍同步至 UI 域
    (* ASYNC_REG = "TRUE" *) reg       [1:0]     ring_full_ui_sync         ; // 环满状态同步至 UI 域
    (* ASYNC_REG = "TRUE" *) reg       [1:0]     capture_running_ui_sync   ; // 块采集状态同步至 UI 域
    (* ASYNC_REG = "TRUE" *) reg       [1:0]     source_busy_ui_sync       ; // 源端活动状态同步至 UI 域

    // 块准入、故障检测和安全排空条件。
    wire                                idle_now_ui               ; // 本拍源端、FIFO 和写端同时空闲
    wire                                capture_fault_adc         ; // 已锁存的采集或写入故障
    wire                                capture_allowed_adc       ; // FIFO 两侧可用且不存在锁存故障
    wire                                sample_gap_now_adc        ; // 进行中的块本拍缺少样点
    wire                                fifo_overflow_now_adc     ; // 待入队拍遇到 FIFO 满
    wire                                block_end_adc             ; // 本拍处于固定块的最后一对样点
    wire                                next_block_available_adc  ; // 累计预留量未达到环容量
    wire                                restart_after_full_adc    ; // 环满后的新 START 满足全部恢复条件
    wire                                take_sample_pair_adc      ; // 本拍实际参与组包
    wire                                pack_beat_now_adc         ; // 本拍凑齐第四对样点
    wire                                take_polar_sample_adc     ; // 源索引0、4、8等样点被保留
    wire                                take_polar_pair_adc       ; // 本拍收齐一对间隔8ns的幅相样点

    //---------------其他信号---------------//
    // 多位数据载荷保持原有字节和样点顺序。
    wire      [31:0]                    reserved_blocks_adc       ; // 模 2^32 的已预留未消费块数
    wire      [63:0]                    sample_pair_adc           ; // 时间相邻的一对样点：相位1、幅度1、相位0、幅度0

    //--------------外部同步窗口控制--------------//
    localparam [1:0] ST_DISARMED = 2'd0; // 未武装，不接受外部同步沿
    localparam [1:0] ST_ARMED    = 2'd1; // 等待新的外部上升沿
    localparam [1:0] ST_DELAY    = 2'd2; // 等待可配置延迟，STOP可以取消
    localparam [1:0] ST_CAPTURE  = 2'd3; // 固定长度连续采样，STOP不截短
    reg  [1:0]  capture_state_adc;
    reg  [1:0]  capture_next_adc;
    reg  [31:0] delay_remaining_adc;
    reg         trigger_overrun_adc;
    reg         sync_previous_adc;
    wire        trigger_edge_adc;
    wire        armed_now_adc;
    reg         armed_status_adc;           // 源域寄存武装状态，跨域前不经过组合逻辑
    reg         capture_running_status_adc; // 仅用于状态观测，不改变实际采样使能和窗口边界
    (* ASYNC_REG = "TRUE" *) reg [1:0] sync_pipe_adc;
    (* ASYNC_REG = "TRUE" *) reg [1:0] armed_ui_sync;
    (* ASYNC_REG = "TRUE" *) reg [1:0] overrun_ui_sync;

    //-------------其他信号连线-------------//
    // 环容量按开始预留，避免已经采集的块覆盖尚未消费的 DDR 槽。
    assign armed_now_adc            = (capture_state_adc == ST_ARMED) && enable &&
                                      capture_allowed_adc && !ring_full_adc && !trigger_overrun_adc;
    assign capture_fault_adc        = fifo_overflow_adc || sample_gap_adc ||
                                      write_timeout_adc_sync[1] || write_error_adc_sync[1]; // 四类故障在 ADC 域合并后禁止新样点
    assign capture_allowed_adc      = fifo_read_ready_adc_sync[1] && !fifo_wr_rst_busy && !capture_fault_adc; // FIFO 两侧已可用且不存在采集故障
    assign raw_xy_adc               = cfg_raw_xy_adc === 1'b1;
    assign selected_valid_adc       = raw_xy_adc ? (raw_adc_valid && !(|raw_adc_error)) :
                                                  (cfg_raw_adc_adc ? raw_adc_valid : valid);
    assign raw_xy_pair_adc          = {{2{raw_adc_y_sample1[13]}}, raw_adc_y_sample1,
                                      {2{raw_adc_sample1[13]}}, raw_adc_sample1,
                                      {2{raw_adc_y_sample0[13]}}, raw_adc_y_sample0,
                                      {2{raw_adc_sample0[13]}}, raw_adc_sample0};
    assign raw_pair_adc             = {{2{raw_adc_sample1[13]}}, raw_adc_sample1,
                                      {2{raw_adc_sample0[13]}}, raw_adc_sample0};
    assign sample_gap_now_adc       = capture_running_adc && !selected_valid_adc; // 只将所选数据源的窗口内缺拍锁存为故障
    assign fifo_overflow_now_adc    = packed_beat_pending_adc && fifo_full;      // 已有完整拍但无写入空间
    assign block_end_adc            = pair_index_adc == (cfg_samples_adc[31:1] - 1'b1);   // 块边界由固定长度确定
    assign reserved_blocks_adc      = started_blocks_adc - consumed_blocks_adc; // 累计游标采用无符号回卷差值
    assign next_block_available_adc = reserved_blocks_adc < cfg_slot_count_adc;           // 仅预留下一块时检查容量
    assign restart_after_full_adc   = enable && !enable_prev_adc;
    assign capture_running_adc      = capture_state_adc == ST_CAPTURE;
    assign trigger_edge_adc         = sync_pipe_adc[1] && !sync_previous_adc;
    assign st_armed                  = armed_ui_sync[1];
    assign st_trigger_overrun        = overrun_ui_sync[1];

    // 源valid仍逐拍检查；抽取只控制组包，不把正常丢弃当成源缺拍。
    assign sample_pair_adc          = {ph1, mag1, ph0, mag0}; // 每个 ADC 时钟输入的 64 bit 样点对
    assign take_sample_pair_adc     = capture_running_adc && selected_valid_adc && capture_allowed_adc;
    assign take_polar_sample_adc    = take_sample_pair_adc && !cfg_raw_adc_adc && !pair_index_adc[0];
    assign take_polar_pair_adc      = take_polar_sample_adc && pair_index_adc[1];
    assign pack_beat_now_adc        = take_sample_pair_adc &&
                                     (raw_xy_adc ? (pair_index_adc[1:0] == 2'd3) :
                                      cfg_raw_adc_adc ? ((pair_index_adc[2:0] == 3'd7) || block_end_adc) :
                                                        ((pair_index_adc[3:0] == 4'd15) || block_end_adc));
    assign fifo_write_en            = packed_beat_pending_adc && !fifo_full && capture_allowed_adc; // 环满不屏蔽最后一个完整拍

    // 空闲必须同时满足源端无活动、FIFO 排空、写状态空闲且 FDMA 无在途事务。
    assign idle_now_ui              = !source_busy_ui_sync[1] && !capture_running_ui_sync[1] && // 本拍源端、FIFO、写入器和 FDMA 均无待处理活动
                         fifo_empty && !fifo_rd_rst_busy &&
                         (st_writer_state == 2'd0) && !fdma_wbusy;

    //-------------输出信号连线-------------//
    // 单比特状态使用原有两级同步结果；空闲额外经过连续四拍确认。
    assign st_fifo_overflow         = fifo_overflow_ui_sync[1];  // FIFO 满导致的采集故障
    assign st_sample_gap            = sample_gap_ui_sync[1];     // 块内源缺拍故障
    assign st_ring_full             = ring_full_ui_sync[1];      // 等待显式停启恢复的环满状态
    assign st_capture_active        = capture_running_ui_sync[1]; // 块内正在接收样点
    assign cursor_idle              = (cursor_state_ui == CURSOR_SEND) && !cursor_send_ui &&
                                      !cursor_received_ui && telemetry_idle_ui;
    assign st_idle                  = (&idle_confirm_ui) && idle_now_ui; // 当前仍空闲且历史四拍均已确认

    //--------------状态机区域--------------//
    // 第一段：消费游标握手状态同步更新。
    always @(posedge ui_clk) begin
        if (!ui_rstn) begin
            cursor_state_ui          <= CURSOR_SEND;
        end else begin
            cursor_state_ui          <= cursor_state_ui_next;
        end
    end

    // 第二段：确认和确认撤销均须完成，才允许刷新下一份多位载荷。
    always @(*) begin
        cursor_state_ui_next = cursor_state_ui; // 等待条件未成立时保持当前阶段
        case (cursor_state_ui)
            // 发送阶段由任务过程锁定载荷并拉高请求。
            CURSOR_SEND: begin
                if (session_pause !== 1'b1) cursor_state_ui_next = CURSOR_WAIT_ACK;
            end

            // 接收确认到达后才撤销源端请求。
            CURSOR_WAIT_ACK: begin
                if (cursor_received_ui) begin
                    cursor_state_ui_next = CURSOR_WAIT_RELEASE;
                end
            end

            // 完整握手结束后才能开始下一轮。
            CURSOR_WAIT_RELEASE: begin
                if (!cursor_received_ui) begin
                    cursor_state_ui_next = CURSOR_SEND;
                end
            end

            // 非法编码返回发送阶段。
            default: begin
                cursor_state_ui_next = CURSOR_SEND;
            end
        endcase
    end

    //-----------状态任务处理区域-----------//
    // 第三段：允许消费游标跳跃，因此发送期间保持整条总线稳定。
    always @(posedge ui_clk) begin
        if (!ui_rstn) begin
            cursor_payload_ui        <= 0;
            cursor_send_ui           <= 1'b0;
        end else begin
            case (cursor_state_ui)
                // 发起一次新的稳定载荷传输。
                CURSOR_SEND: begin
                    if (session_pause !== 1'b1) begin
                        cursor_payload_ui <= consumed_blocks_ui;
                        cursor_send_ui    <= 1'b1;
                    end
                end

                // 确认后撤销发送；载荷仍保持到本轮握手结束。
                CURSOR_WAIT_ACK: begin
                    if (cursor_received_ui) begin
                        cursor_send_ui <= 1'b0;
                    end
                end

                // 等待确认撤销和异常编码时，均沿用原来的寄存保持行为。
                default: begin
                end
            endcase
        end
    end

    //-----------主要任务处理区域-----------//
    // ADC 域只在 XPM 指示载荷有效时更新消费游标。
    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            consumed_blocks_adc      <= 0;
        end else if (cursor_valid_adc) begin
            consumed_blocks_adc      <= cursor_value_adc;
        end
    end

    // UI 至 ADC 的可用/故障反馈，以及 ADC 源端仍可能产生数据的状态。
    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            fifo_read_ready_adc_sync <= 0;
            write_timeout_adc_sync   <= 0;
            write_error_adc_sync     <= 0;
            source_busy_adc          <= 1'b1; // 复位恢复期间不能提前报告空闲
        end else begin
            fifo_read_ready_adc_sync <= {fifo_read_ready_adc_sync[0], fifo_read_ready_ui};
            write_timeout_adc_sync   <= {write_timeout_adc_sync[0], st_write_timeout};
            write_error_adc_sync     <= {write_error_adc_sync[0], st_write_error};
            source_busy_adc          <= enable || (capture_state_adc == ST_DELAY) || capture_running_adc ||
                                        packed_beat_pending_adc || fifo_wr_rst_busy;
        end
    end

    // 组合准入条件及 FSM 译码先在 ADC 域寄存，再进入 UI 域同步器。
    // 状态观察增加一个 ADC 周期；采样、组包和 FDMA 时序保持不变。
    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            armed_status_adc           <= 1'b0;
            capture_running_status_adc <= 1'b0;
        end else begin
            armed_status_adc           <= armed_now_adc;
            capture_running_status_adc <= capture_running_adc;
        end
    end

    // ADC 状态同步到 UI 域，保持原有两级结构和复位安全电平。
    always @(posedge ui_clk) begin
        if (!ui_rstn) begin
            fifo_read_ready_ui       <= 0;
            fifo_overflow_ui_sync    <= 0;
            sample_gap_ui_sync       <= 0;
            ring_full_ui_sync        <= 0;
            capture_running_ui_sync  <= 0;
            source_busy_ui_sync      <= 2'b11;
            armed_ui_sync            <= 2'b00;
            overrun_ui_sync          <= 2'b00;
        end else begin
            fifo_read_ready_ui       <= !fifo_rd_rst_busy;
            fifo_overflow_ui_sync    <= {fifo_overflow_ui_sync[0], fifo_overflow_adc};
            sample_gap_ui_sync       <= {sample_gap_ui_sync[0], sample_gap_adc};
            ring_full_ui_sync        <= {ring_full_ui_sync[0], ring_full_adc};
            capture_running_ui_sync  <= {capture_running_ui_sync[0], capture_running_status_adc};
            source_busy_ui_sync      <= {source_busy_ui_sync[0], source_busy_adc};
            armed_ui_sync            <= {armed_ui_sync[0], armed_status_adc};
            overrun_ui_sync          <= {overrun_ui_sync[0], trigger_overrun_adc};
        end
    end

    // 任意一拍不空闲都会清除确认历史，防止残留数据尚未排尽就允许重启。
    always @(posedge ui_clk) begin
        if (!ui_rstn || !idle_now_ui) begin
            idle_confirm_ui          <= 4'b0000;
        end else begin
            idle_confirm_ui          <= {idle_confirm_ui[2:0], 1'b1};
        end
    end

    // 环满恢复只识别 enable 上升沿，消费游标前进本身不会自动重启。
    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            enable_prev_adc          <= 1'b0;
        end else begin
            enable_prev_adc          <= enable;
        end
    end

    // 同步器仅第一拍接触异步管脚；持续高电平只产生一次上升沿。
    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            sync_pipe_adc     <= 2'b00;
            sync_previous_adc <= 1'b0;
        end else begin
            sync_pipe_adc     <= {sync_pipe_adc[0], sync_fpga};
            sync_previous_adc <= sync_pipe_adc[1];
        end
    end

    // 第一段：采集状态寄存。既有 FIFO 和数据样点观察信号不改变层次。
    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            capture_state_adc <= ST_DISARMED;
        end else begin
            capture_state_adc <= capture_next_adc;
        end
    end

    // 第二段：延迟期间 STOP 取消待采窗口；已经采样则完成最后一对。
    always @(*) begin
        capture_next_adc = capture_state_adc;
        if (!capture_allowed_adc || sample_gap_now_adc || fifo_overflow_now_adc) begin
            capture_next_adc = ST_DISARMED;
        end else begin
            case (capture_state_adc)
                ST_DISARMED: begin
                    if (enable && !ring_full_adc && !trigger_overrun_adc) begin
                        capture_next_adc = ST_ARMED;
                    end
                end
                ST_ARMED: begin
                    if (!enable || ring_full_adc || trigger_overrun_adc) begin
                        capture_next_adc = ST_DISARMED;
                    end else if (trigger_edge_adc && next_block_available_adc) begin
                        if (cfg_delay_adc == 0) begin
                            capture_next_adc = ST_CAPTURE;
                        end else begin
                            capture_next_adc = ST_DELAY;
                        end
                    end
                end
                ST_DELAY: begin
                    if (!enable) begin
                        capture_next_adc = ST_DISARMED;
                    end else if (delay_remaining_adc == 1) begin
                        capture_next_adc = ST_CAPTURE;
                    end
                end
                ST_CAPTURE: begin
                    if (block_end_adc) begin
                        if (enable && !trigger_overrun_adc && !trigger_edge_adc) begin
                            capture_next_adc = ST_ARMED;
                        end else begin
                            capture_next_adc = ST_DISARMED;
                        end
                    end
                end
                default: capture_next_adc = ST_DISARMED;
            endcase
        end
    end

    // 第三段：窗口开始时才预留环槽；延迟阶段取消不会占用一个虚假槽位。
    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            pair_index_adc      <= 0;
            started_blocks_adc  <= 0;
            ring_full_adc       <= 1'b0;
            delay_remaining_adc <= 0;
            trigger_overrun_adc <= 1'b0;
        end else begin
            if (restart_after_full_adc) begin
                ring_full_adc       <= 1'b0;
                trigger_overrun_adc <= 1'b0;
            end
            if (trigger_edge_adc &&
                ((capture_state_adc == ST_DELAY) || (capture_state_adc == ST_CAPTURE))) begin
                trigger_overrun_adc <= 1'b1;
            end
            case (capture_state_adc)
                ST_DISARMED: begin
                    pair_index_adc <= 0;
                end
                ST_ARMED: begin
                    pair_index_adc <= 0;
                    if (armed_now_adc && trigger_edge_adc) begin
                        if (!next_block_available_adc) begin
                            ring_full_adc <= 1'b1;
                        end else if (cfg_delay_adc == 0) begin
                            started_blocks_adc <= started_blocks_adc + 1'b1;
                        end else begin
                            delay_remaining_adc <= cfg_delay_adc;
                        end
                    end
                end
                ST_DELAY: begin
                    if (enable && capture_allowed_adc) begin
                        if (delay_remaining_adc == 1) begin
                            started_blocks_adc <= started_blocks_adc + 1'b1;
                        end else begin
                            delay_remaining_adc <= delay_remaining_adc - 1'b1;
                        end
                    end
                end
                ST_CAPTURE: begin
                    if (block_end_adc) begin
                        pair_index_adc <= 0;
                    end else if (take_sample_pair_adc) begin
                        pair_index_adc <= pair_index_adc + 1'b1;
                    end
                end
                default: pair_index_adc <= 0;
            endcase
        end
    end

    // 缺拍和溢出独立锁存到复位，避免短暂异常被后续正常数据掩盖。
    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            sample_gap_adc           <= 0;
            fifo_overflow_adc        <= 0;
        end else if (capture_allowed_adc) begin
            if (sample_gap_now_adc) begin
                sample_gap_adc    <= 1;
            end
            if (fifo_overflow_now_adc) begin
                fifo_overflow_adc <= 1;
            end
        end
    end

    // 幅相窗口内4取1：先保存前点，再配对；原始模式保留相邻两点。
    // 幅相拍在最后一个源周期确认后提交，尾部被丢弃的源周期也必须valid。
    // pack_shift移动的是上一对；当前polar_pair在随后奇数源周期参与末拍拼接。
    always @(posedge clk_adc) begin
        if (!rstn_adc) begin
            pack_shift_adc           <= 0;
            polar_first_adc          <= 0;
            polar_pair_adc           <= 0;
            raw_shift_adc            <= 0;
            raw_xy_shift_adc         <= 0;
            packed_beat_adc          <= 0;
            packed_beat_pending_adc  <= 0;
        end else begin
            packed_beat_pending_adc  <= pack_beat_now_adc && !fifo_overflow_now_adc;
            if (take_sample_pair_adc && raw_xy_adc) begin
                raw_xy_shift_adc <= {raw_xy_pair_adc, raw_xy_shift_adc[191:64]};
            end
            if (take_sample_pair_adc && cfg_raw_adc_adc) begin
                raw_shift_adc        <= {raw_pair_adc, raw_shift_adc[223:32]};
            end
            if (take_polar_sample_adc && !pair_index_adc[1]) begin
                polar_first_adc      <= sample_pair_adc[31:0];
            end
            if (take_polar_pair_adc) begin
                polar_pair_adc       <= {sample_pair_adc[31:0], polar_first_adc};
                pack_shift_adc       <= {polar_pair_adc, pack_shift_adc[191:64]};
            end
            if (pack_beat_now_adc) begin
                if (raw_xy_adc) begin
                    packed_beat_adc <= {raw_xy_pair_adc, raw_xy_shift_adc};
                end else if (!cfg_raw_adc_adc) begin
                    // N保持8源点对齐，幅相末拍可能含2、4、6或8个有效点。
                    case (pair_index_adc[3:2])
                        2'd0: packed_beat_adc <= {192'd0, polar_pair_adc};
                        2'd1: packed_beat_adc <= {128'd0, polar_pair_adc, pack_shift_adc[191:128]};
                        2'd2: packed_beat_adc <= {64'd0, polar_pair_adc, pack_shift_adc[191:64]};
                        default: packed_beat_adc <= {polar_pair_adc, pack_shift_adc};
                    endcase
                end else if (pair_index_adc[2:0] == 3'd7) begin
                    packed_beat_adc  <= {raw_pair_adc, raw_shift_adc};
                end else begin
                    // 窗口始终8点对齐；原始模式末拍可能只有8点，高128位固定补零。
                    packed_beat_adc  <= {128'd0, raw_pair_adc, raw_shift_adc[223:128]};
                end
            end
        end
    end

    //------------模块实例化区域------------//
    // 任意跨度的消费游标使用 bundled-data 握手跨域，保持原同步级数和内部确认模式。
    xpm_cdc_handshake #( // 累计消费游标的多位稳定载荷握手
        .DEST_EXT_HSK             (0                                 ), // XPM 内部完成目的域握手
        .DEST_SYNC_FF             (2                                 ), // 目的域同步级数
        .SRC_SYNC_FF              (2                                 ), // 源域确认同步级数
        .WIDTH                    (32                                ) // 累计消费游标位宽
    )
    // 消费游标握手实例，避免跳变多位总线跨域撕裂。
    u_consumed_cursor_cdc (
        .src_clk                  (ui_clk                            ), // 消费游标来源时钟
        .src_in                   (cursor_payload_ui                 ), // 握手期间保持的多位载荷
        .src_send                 (cursor_send_ui                    ), // 发起载荷发送
        .src_rcv                  (cursor_received_ui                ), // 返回源端的接收确认
        .dest_clk                 (clk_adc                           ), // 消费游标使用域
        .dest_out                 (cursor_value_adc                  ), // 同步后的稳定游标
        .dest_req                 (cursor_valid_adc                  ), // 接收载荷有效指示
        .dest_ack                 (1'b0                              ) // 内部握手模式下保留原常量连接
    );

    // ADC 写、UI 读的 FWFT FIFO；正常 STOP 只排空，不复位 FIFO。
    xpm_cdc_single #(.SRC_INPUT_REG(1), .DEST_SYNC_FF(2), .INIT_SYNC_FF(1)) u_telemetry_pause_cdc (
        .src_clk(ui_clk), .src_in(session_pause === 1'b1),
        .dest_clk(clk_adc), .dest_out(telemetry_pause_adc)
    );
    xpm_cdc_single #(.SRC_INPUT_REG(1), .DEST_SYNC_FF(2), .INIT_SYNC_FF(1)) u_telemetry_idle_cdc (
        .src_clk(clk_adc), .src_in(telemetry_pause_adc && !highwater_send_adc && !highwater_received_adc),
        .dest_clk(ui_clk), .dest_out(telemetry_idle_ui)
    );
    xpm_cdc_handshake #(.WIDTH(10), .DEST_EXT_HSK(0), .DEST_SYNC_FF(2), .SRC_SYNC_FF(2)) u_highwater_cdc (
        .src_clk(clk_adc), .src_in(highwater_payload_adc), .src_send(highwater_send_adc),
        .src_rcv(highwater_received_adc), .dest_clk(ui_clk), .dest_out(highwater_value_ui),
        .dest_req(highwater_valid_ui), .dest_ack(1'b0)
    );
    fifo_256x512 u_fifo ( // FWFT 跨域缓冲，正常停止后继续排空
        .wr_data_count            (fifo_write_count                  ),
        .rd_data_count            (fifo_read_count                   ),
        .rst                      (!rstn_adc                         ), // 保留原 FIFO 复位来源和极性
        .wr_clk                   (clk_adc                           ), // 打包数据写入时钟
        .wr_en                    (fifo_write_en                     ), // 完整数据拍入队
        .din                      (packed_beat_adc                   ), // 上一拍已合成的 256 bit 数据
        .full                     (fifo_full                         ), // ADC 域容量反馈
        .wr_rst_busy              (fifo_wr_rst_busy                  ), // ADC 写端复位恢复状态
        .rd_clk                   (ui_clk                            ), // FDMA 数据读取时钟
        .rd_en                    (fifo_read_en                      ), // 实际被写端接受后出队
        .dout                     (fifo_read_data                    ), // FWFT 当前队首
        .empty                    (fifo_empty                        ), // UI 域空状态
        .rd_rst_busy              (fifo_rd_rst_busy                  ) // UI 读端复位恢复状态
    );

    // 窗口写入器；保持 u_writer 层次和调试编码，槽几何由配置控制器提供。
    fdma_frame_wr #( // 固定块 FDMA 写入控制器
        .N_FRAMES                 (N_FRAMES                          ), // 数据环槽数量
        .FRAME_BASE               (FRAME_BASE                        ), // 首槽字节地址
        .FRAME_BEATS              (FRAME_BEATS                       ), // 固定块长度
        .STALL_CYCLES             (STALL_CYCLES                      ), // 无进展看门狗周期
        .RUNTIME_CONFIG           (1                                 ), // 排空后提交运行时窗口长度
        .RUNTIME_GEOMETRY         (1                                 ), // 槽跨度等于窗口实际字节数
        .SLOT_BYTES               (SLOT_BYTES                        ) // 固定槽跨度
    )
    // 逐块写入环形槽，并返回完成游标与写事务故障。
    u_writer (
        .clk                      (ui_clk                            ), // UI 域事务时钟
        .rstn                     (ui_rstn                           ), // 低有效同步复位
        .cfg_apply                (cfg_apply_ui                      ), // 排空时提交当前窗口配置
        .cfg_frame_beats          (cfg_slot_bytes_ui[20:5]           ), // 两种模式均使用对齐后的槽字节数除32
        .cfg_slot_bytes           (cfg_slot_bytes_ui                 ),
        .cfg_last_addr            (cfg_last_addr_ui                  ),
        .cfg_start_addr           (cfg_first_addr_ui                 ),
        .produced_total          (produced_total                    ),
        .fdma_werror              (fdma_werror                       ),
        .write_error              (st_write_error                    ),
        .source_fault             (st_fifo_overflow || st_sample_gap ), // 源故障阻止正常块发布
        .fifo_dout                (fifo_read_data                    ), // FWFT 当前拍
        .fifo_empty               (fifo_empty || fifo_rd_rst_busy    ), // 复位未完成时也视为空
        .fifo_rd_en               (fifo_read_en                      ), // 真正接受数据后弹出
        .frame_wr_cnt             (st_frame_wr_cnt                   ), // 累计正常完成块数
        .write_timeout            (st_write_timeout                  ), // 事务看门狗故障
        .state_debug              (st_writer_state                   ), // 原有写入阶段编码
        .fdma_waddr               (fdma_waddr                        ), // 环形槽地址
        .fdma_wareq               (fdma_wareq                        ), // 持续写请求
        .fdma_wsize               (fdma_wsize                        ), // 256 bit 数据拍数
        .fdma_wbusy               (fdma_wbusy                        ), // FDMA 在途反馈
        .fdma_wdata               (fdma_wdata                        ), // 数据拍总线
        .fdma_wvalid              (fdma_wvalid                       ), // 数据有效
        .fdma_wready              (fdma_wready                       ) // 本拍接收许可
    );

    //-------------参数检查区域-------------//
    // synthesis translate_off
    // 检查固定块几何及模 2^32 游标差值所需的环容量范围。
    initial begin
        if (FRAME_BEATS < 1 || FRAME_BEATS > 65535 || N_FRAMES < 1 ||
            N_FRAMES >= 32'h80000000 || SLOT_BYTES != FRAME_BEATS * 32) begin
            $fatal(1, "Invalid continuous capture geometry");
        end
    end
    // synthesis translate_on

endmodule
