`timescale 1ns / 1ps

////////////////////////////////////English///////////////////////////////////////
// Company:         User project; owner unspecified
// Engineer:        AI-assisted RTL refactor
// Create Date:     2026/11/20
// Design Name:     capture_ring_manager
// Module Name:     capture_ring_manager
// Description:     DDR ACK polling and coherent capture-status mailbox publication.
// Simulations:     See the accompanying verification report.
// Referrences:     spec/capture_ring_manager_spec.md
// Dependencies:    Project FDMA read channel and metadata write arbiter
// Version:         V1.1
// Revision Date:   2026/11/20
// History:
// Time             Version     Revised by        Contents
// 2026/11/20       V1.0        AI-assisted       Separate mailbox states and transaction tasks.
// 2026/11/20       V1.1        AI-assisted       Align columns and document ACK and timeout rules.
///////////////////////////////////Chinese////////////////////////////////////////
// 版权归属:        用户工程，权利人未指定
// 开发人员:        AI 辅助整理
// 创建日期:        2026年11月20日
// 设计名称:        capture_ring_manager
// 模块名称:        capture_ring_manager
// 模块说明:        轮询消费 ACK 并发布采集状态，两个邮箱各占一个 256 bit 数据拍。
// 仿真工程:        具体检查范围与结果见随附验证报告。
// 参考资料:        spec/capture_ring_manager_spec.md
// 依赖文件:        工程 FDMA 读通道及元数据写仲裁器
// 当前版本:        V1.1
// 修订日期:        2026年11月20日
// 修订历史:
// 时间             版本        修订人            修订内容
// 2026年11月20日   V1.0        AI 辅助           分离邮箱状态跳转与事务动作
// 2026年11月20日   V1.1        AI 辅助           整理列布局，说明消费范围、快照和超时行为

module capture_ring_manager #(
    parameter   integer   BLOCK_BYTES    = 1048576 , // 一个数据块的字节数
    parameter   integer   BLOCK_COUNT    = 2047    , // 环形数据槽数量
    parameter   integer   POLL_CYCLES    = 30000   , // 两次 ACK 读取之间的空闲计数周期
    parameter   integer   TIMEOUT_CYCLES = 300000 , // 读写各自连续无进展的周期上限
    parameter   integer   SESSION_MODE   = 0        , // 完整消费位置由会话控制器提供
    parameter   integer   WINDOW_MODE    = 0        // 窗口模式使用动态几何和协议号2
) (
    // UI 域时钟、同步复位与采集状态。
    input                     clk               , // FDMA UI 域时钟
    input                     rstn              , // 低有效同步复位
    input       [ 31:0]       produced_blocks   , // DDR 已提交的累计正常块数
    input                     capture_active    , // 采集端正在接收一个数据块
    input                     capture_idle      , // 采集写入链已经排空
    input       [  3:0]       capture_faults    , // 采集故障位，保留现有状态包布局
    input       [ 15:0]       command_sequence  , // 主机命令累计序号，写入状态高位

    // 主机消费确认与邮箱故障。
    output      [ 31:0]       consumed_blocks   , // 合法 ACK 确认的累计消费游标
    output                    ready             , // ACK 初始化完成且无邮箱故障
    output                    ack_error         , // ACK 魔数、版本或消费范围错误
    output                    read_timeout      , // ACK 读事务无进展超时
    output                    write_timeout     , // 邮箱写事务无进展超时

    // 元数据写通道，经仲裁器写 ACK 初始化或采集状态。
    output      [ 31:0]       meta_waddr        , // ACK 地址 0x00 或状态地址 0x20
    output                    meta_wareq        , // 持续写请求，等待 busy 接单
    output      [255:0]       meta_wdata        , // 一个完整邮箱数据拍
    output                    meta_wvalid       , // 本拍元数据有效
    input                     meta_wbusy        , // 元数据写事务进行中
    input                     meta_wready       , // 本拍元数据被接收

    // ACK 邮箱读通道，固定读取一个 256 bit 数据拍。
    output      [ 31:0]       fdma_raddr        , // ACK 邮箱字节地址
    output                    fdma_rareq        , // 等待接单时保持读请求
    output      [ 15:0]       fdma_rsize        , // 固定读取一拍
    output                    fdma_rready       , // 当前状态允许接收 ACK 数据
    input                     fdma_rbusy        , // FDMA 读事务进行中
    input       [255:0]       fdma_rdata        , // 当前读出的 ACK 数据
    input                     fdma_rvalid       , // 当前读数据有效

    // 窗口模式额外状态；固定块模式不会读取这些端口。
    input       [31:0]        window_slot_bytes , // 当前窗口字节数
    input       [31:0]        window_slot_count , // 当前环可容纳的完整窗口数
    input       [4:0]         window_flags      , // flags[14:10]：armed/overrun/config_error/config_busy/raw_adc
    input       [31:0]        session_consumed  , // 会话控制器验证后的消费低位
    input                    session_pause     , // 初始化期间停止发布新邮箱事务
    output                   mailbox_idle      , // 已承诺的邮箱事务全部结束
    input                    raw_xy_mode       , // 双路RAW发布协议号7
    input                    write_error         // 任意DDR写应答错误，禁止新邮箱事务
);

    //-------------配置参数区域-------------//
    // 邮箱保持原有小端魔数、版本及字段布局。
    localparam  [31:0]    ACK_MAGIC     = 32'h314b4341; // 小端 ASCII "ACK1"
    localparam  [31:0]    STATUS_MAGIC  = 32'h31504143; // 小端 ASCII "CAP1"
    localparam  integer   POLL_WIDTH    = (POLL_CYCLES < 2) ? 1 : $clog2(POLL_CYCLES); // 至少一位轮询计数
    localparam  integer   TIMEOUT_WIDTH = (TIMEOUT_CYCLES < 2) ? 1 : $clog2(TIMEOUT_CYCLES); // 至少一位无进展计数

    //-------------状态参数区域-------------//
    // 写状态从 ACK 初始化请求开始；读状态从空闲开始。
    localparam  [2:0]     W_REQUEST     = 0; // 等待写请求被接单
    localparam  [2:0]     W_DATA        = 1; // 发送一拍邮箱数据
    localparam  [2:0]     W_RESPONSE    = 2; // 等待写应答全部完成
    localparam  [2:0]     W_IDLE        = 3; // 比较实时状态与已发布快照

    localparam  [2:0]     R_IDLE        = 0; // ready 有效时累计轮询间隔
    localparam  [2:0]     R_REQUEST     = 1; // 等待 ACK 读请求被接单
    localparam  [2:0]     R_DATA        = 2; // 接收并缓存一拍 ACK
    localparam  [2:0]     R_RESPONSE    = 3; // 等待读事务结束后验证消费游标

    //---------------计数信号---------------//
    // 轮询只在空闲状态推进；看门狗分别记录读写的连续无进展周期。
    reg       [POLL_WIDTH-1:0]     poll_count             ; // 下一次 ACK 轮询前的等待进度
    reg       [TIMEOUT_WIDTH-1:0]  read_stall             ; // 读事务连续无进展周期数
    reg       [TIMEOUT_WIDTH-1:0]  write_stall            ; // 写事务连续无进展周期数

    //--------------状态机信号--------------//
    // 读写状态机独立运行，保留所有既有编码。
    reg       [2:0]                write_state            ; // 当前邮箱写阶段
    reg       [2:0]                read_state             ; // 当前 ACK 读阶段
    reg       [2:0]                write_state_next       ; // 下一写阶段
    reg       [2:0]                read_state_next        ; // 下一读阶段

    //--------------寄存器信号--------------//
    // 快照锁定后，在整个写事务期间不再跟随外部采集状态变化。
    reg                            flag_ack_initializing  ; // 当前写事务正在初始化 ACK 邮箱
    reg                            ack_initialized        ; // ACK 零游标已写完并收齐应答
    reg       [255:0]              status_snapshot        ; // 下一次状态写入的完整载荷
    reg       [255:0]              published_status       ; // 最近一次已写完的状态载荷
    reg       [255:0]              received_ack           ; // 当前读事务缓存的完整 ACK

    //---------------标志信号---------------//
    // 事务进展与 ACK 合法性。
    wire                           initializing_ack       ; // 保留既有观测路径，直接映射初始化标志
    wire                           meta_write_progress    ; // 写请求、数据或应答本拍有进展
    wire                           ack_valid              ; // ACK 魔数、版本与消费增量均合法
    wire                           read_progress          ; // 读请求、数据或结束本拍有进展

    //---------------其他信号---------------//
    // 累计游标以模 2^32 差值核对，允许一次 ACK 消费多个已提交块。
    wire      [31:0]               flags                  ; // 状态包高 32 bit 的命令序号和状态位
    wire      [255:0]              current_status         ; // 本拍实时采集状态包
    wire      [31:0]               ack_advance            ; // 本次 ACK 比当前消费游标前进的块数
    wire      [31:0]               committed_available    ; // 已提交且尚未消费的正常块数

    //---------------输出信号---------------//
    // 消费游标只在合法 ACK 的读事务结束后更新；故障锁存到复位。
    reg       [31:0]               consumed_blocks_o      ; // 已验证的累计消费游标
    reg                            ack_error_o            ; // 邮箱协议或消费范围错误
    reg                            read_timeout_o         ; // ACK 读无进展超时
    reg                            write_timeout_o        ; // 邮箱写无进展超时

    //-------------其他信号连线-------------//
    // 状态包从低到高依次为：魔数、版本、数据基址、块字节数、槽数、生产游标、消费游标、标志。
    assign initializing_ack    = flag_ack_initializing; // 保留调试所用的原别名
    assign flags               = {command_sequence, (write_error === 1'b1), (WINDOW_MODE ? window_flags : 5'd0), write_timeout_o, read_timeout_o, ack_error_o, // 命令序号与邮箱、采集状态按原有位域组合
                               capture_faults, !capture_idle, capture_active, ready};
    assign current_status      = { // 完整状态载荷，准备发布时由快照寄存器锁定
        flags, consumed_blocks_o, produced_blocks,
        (WINDOW_MODE ? window_slot_count : BLOCK_COUNT[31:0]),
        (WINDOW_MODE ? window_slot_bytes : BLOCK_BYTES[31:0]),
        32'h00100000, (WINDOW_MODE ? ((raw_xy_mode === 1'b1) ? 32'd7 :
                     (window_flags[4] ? (SESSION_MODE ? 32'd5 : 32'd3) : 32'd6)) : 32'd1), STATUS_MAGIC
    };

    // 进展会清除相应看门狗，单纯等待 busy/ready/data 不算进展。
    assign meta_write_progress = ((write_state == W_REQUEST) && meta_wbusy) || // 写接单、数据接收或应答结束均算有效进展
                                 ((write_state == W_DATA) && meta_wready) ||
                                 ((write_state == W_RESPONSE) && !meta_wbusy);
    assign ack_advance         = received_ack[95:64] - consumed_blocks_o;     // ACK 允许跨越多个块
    assign committed_available = produced_blocks - consumed_blocks_o;      // 只能确认已经正常写完的块
    assign ack_valid           = (received_ack[31:0] == ACK_MAGIC) && // 三项校验同时通过才允许推进消费游标
                                 (received_ack[63:32] == 32'd1) &&
                                 (ack_advance <= committed_available);
    assign read_progress       = ((read_state == R_REQUEST) && fdma_rbusy) || // 读请求接单、收到数据或事务结束时重新计时
                                 ((read_state == R_DATA) && fdma_rvalid) ||
                                 ((read_state == R_RESPONSE) && !fdma_rbusy);

    //-------------输出信号连线-------------//
    // 初始化完成及所有邮箱故障共同决定是否允许发起新轮询。
    assign mailbox_idle        = (write_state == W_IDLE) && (read_state == R_IDLE) && !meta_wbusy && !fdma_rbusy;
    assign consumed_blocks     = consumed_blocks_o; // 合法消费游标直接桥接
    assign ack_error           = ack_error_o;        // 协议错误持续可见
    assign read_timeout        = read_timeout_o;     // 读事务超时持续可见
    assign write_timeout       = write_timeout_o;    // 写事务超时持续可见
    assign ready               = ack_initialized && !ack_error_o && !read_timeout_o && !write_timeout_o &&
                                 (write_error !== 1'b1); // 写错误不允许重建或重新武装

    // 首个写事务清空 ACK 游标，此后只发布采集状态快照。
    assign meta_waddr          = flag_ack_initializing ? 32'h00000000 : 32'h00000020; // 初始化写 ACK 邮箱，正常发布写状态邮箱
    assign meta_wareq          = (write_state == W_REQUEST) && rstn; // 请求保持到仲裁器回传 busy
    assign meta_wvalid         = write_state == W_DATA;    // 数据阶段只有一拍
    assign meta_wdata          = flag_ack_initializing ? // 初始化清零消费游标，正常事务发送锁定快照
                        {160'd0, 32'd0, 32'd1, ACK_MAGIC} : status_snapshot;

    // ACK 邮箱地址和读取长度固定，ready 仅在接收数据阶段拉高。
    assign fdma_raddr          = 32'h00000000; // ACK 固定存放于 DDR 起始字节地址
    assign fdma_rsize          = 16'd1; // 每次轮询只读取一个 256 bit 数据拍
    assign fdma_rareq          = read_state == R_REQUEST; // 读接单前持续请求，不受后续 ready 变化撤销
    assign fdma_rready         = read_state == R_DATA; // 只在 ACK 数据接收阶段允许读数据握手

    //--------------状态机区域--------------//
    // 写第一段：复位后先初始化 ACK，防止旧消费游标释放新一轮数据槽。
    always @(posedge clk) begin
        if (!rstn) begin
            write_state           <= W_REQUEST;
        end else begin
            write_state           <= write_state_next;
        end
    end

    // 写第二段：接单、发送单拍、等应答；空闲时仅在状态变化后启动发布。
    always @(*) begin
        write_state_next = write_state; // 未发生有效握手时保持
        case (write_state)
            // 请求等待：仲裁器获得端口并被 FDMA 接单后回传 busy。
            W_REQUEST: begin
                if (meta_wbusy) begin
                    write_state_next = W_DATA;
                end
            end

            // 单拍数据：ready 确认接收后转入应答等待。
            W_DATA: begin
                if (meta_wready) begin
                    write_state_next = W_RESPONSE;
                end
            end

            // 应答等待：busy 拉低后才能记录发布完成。
            W_RESPONSE: begin
                if (!meta_wbusy) begin
                    write_state_next = W_IDLE;
                end
            end

            // 空闲：本拍变化先锁定快照，下一拍从请求阶段发送。
            W_IDLE: begin
                if (current_status != published_status && session_pause !== 1'b1 && write_error !== 1'b1) begin
                    write_state_next = W_REQUEST;
                end
            end

            // 非法编码恢复到空闲，沿用原有错误恢复行为。
            default: begin
                write_state_next = W_IDLE;
            end
        endcase
    end

    // 读第一段：复位后等待 ACK 初始化和轮询间隔。
    always @(posedge clk) begin
        if (!rstn) begin
            read_state            <= R_IDLE;
        end else begin
            read_state            <= read_state_next;
        end
    end

    // 读第二段：ready 只限制新轮询，在途事务仍按接单、数据、应答顺序收尾。
    always @(*) begin
        read_state_next  = read_state; // 各握手等待期间保持当前阶段
        case (read_state)
            // 空闲：邮箱可用且轮询间隔到达才请求。
            R_IDLE: begin
                if (!SESSION_MODE && ready && (poll_count == POLL_CYCLES - 1)) begin
                    read_state_next  = R_REQUEST;
                end
            end

            // 等接单：请求保持到 busy 拉高。
            R_REQUEST: begin
                if (fdma_rbusy) begin
                    read_state_next  = R_DATA;
                end
            end

            // 接收数据：本管理器只读取一拍。
            R_DATA: begin
                if (fdma_rvalid) begin
                    read_state_next  = R_RESPONSE;
                end
            end

            // 等结束：缓存 ACK 后仍等 busy 拉低，才允许更新消费游标。
            R_RESPONSE: begin
                if (!fdma_rbusy) begin
                    read_state_next  = R_IDLE;
                end
            end

            // 非法编码恢复到空闲。
            default: begin
                read_state_next  = R_IDLE;
            end
        endcase
    end

    //-----------状态任务处理区域-----------//
    // 写第三段：快照在请求前锁定；应答结束后才更新已发布记录。
    always @(posedge clk) begin
        if (!rstn) begin
            flag_ack_initializing <= 1'b1;
            ack_initialized       <= 1'b0;
            status_snapshot       <= 0;
            published_status      <= 0;
        end else begin
            case (write_state)
                // 第一个完成事务释放初始化屏障，之后的事务提交状态快照。
                W_RESPONSE: begin
                    if (!meta_wbusy && write_error !== 1'b1) begin
                        if (flag_ack_initializing) begin
                            flag_ack_initializing <= 1'b0;
                            ack_initialized       <= 1'b1;
                        end else begin
                            published_status      <= status_snapshot;
                        end
                    end
                end

                // 同一次状态写事务使用同一个快照，不混合不同时刻的字段。
                W_IDLE: begin
                    if (current_status != published_status) begin
                        status_snapshot <= current_status;
                    end
                end

                // 请求与数据阶段保持全部载荷。
                default: begin
                end
            endcase
        end
    end

    // 读第三段：先缓存 ACK，等事务结束再验证魔数、版本和消费范围。
    always @(posedge clk) begin
        if (!rstn) begin
            poll_count            <= 0;
            consumed_blocks_o     <= 0;
            received_ack          <= 0;
            ack_error_o           <= 1'b0;
        end else begin
            if (SESSION_MODE) consumed_blocks_o <= session_consumed;
            case (read_state)
                // 轮询间隔只在空闲且 ready 时计数，故障后不再发起新轮询。
                R_IDLE: begin
                    if (!ready) begin
                        poll_count      <= 0;
                    end else if (poll_count == POLL_CYCLES - 1) begin
                        poll_count      <= 0;
                    end else begin
                        poll_count      <= poll_count + 1'b1;
                    end
                end

                // 接收阶段锁定完整的单拍载荷。
                R_DATA: begin
                    if (fdma_rvalid) begin
                        received_ack    <= fdma_rdata;
                    end
                end

                // 合法 ACK 可以一次释放多个块，非法 ACK 不改变消费游标。
                R_RESPONSE: begin
                    if (!fdma_rbusy) begin
                        if (ack_valid) begin
                            consumed_blocks_o     <= received_ack[95:64];
                        end else begin
                            ack_error_o           <= 1'b1; // 错误锁存到复位
                        end
                    end
                end

                // 在途等待不推进轮询计数，也不提前发布消费游标。
                default: begin
                end
            endcase
        end
    end

    // 读写看门狗各自计时；超时撤销 ready，但不取消已发出的请求或在途握手。
    always @(posedge clk) begin
        if (!rstn) begin
            write_stall           <= 0;
            read_stall            <= 0;
            write_timeout_o       <= 1'b0;
            read_timeout_o        <= 1'b0;
        end else begin
            if ((write_state == W_IDLE) || meta_write_progress) begin
                write_stall <= 0; // 写空闲或有进展时重新计时
            end else if (!write_timeout_o) begin
                if (write_stall == TIMEOUT_CYCLES - 1) begin
                    write_timeout_o <= 1'b1;
                end else begin
                    write_stall     <= write_stall + 1'b1;
                end
            end

            if ((read_state == R_IDLE) || read_progress) begin
                read_stall  <= 0; // 读空闲或有进展时重新计时
            end else if (!read_timeout_o) begin
                if (read_stall == TIMEOUT_CYCLES - 1) begin
                    read_timeout_o  <= 1'b1;
                end else begin
                    read_stall      <= read_stall + 1'b1;
                end
            end
        end
    end

    //-------------参数检查区域-------------//
    // synthesis translate_off
    // 邮箱数据拍为 32 字节；轮询和超时周期必须为正数。
    initial begin
        if (BLOCK_COUNT < 1 || BLOCK_BYTES < 32 || BLOCK_BYTES % 32 != 0 ||
            POLL_CYCLES < 1 || TIMEOUT_CYCLES < 1) begin
            $fatal(1, "Invalid ring geometry or mailbox timing");
        end
    end
    // synthesis translate_on

endmodule
