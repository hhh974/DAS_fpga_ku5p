`timescale 1ns / 1ps

////////////////////////////////////English///////////////////////////////////////
// Company:         User project; owner unspecified
// Engineer:        AI-assisted RTL refactor
// Create Date:     2026/11/20
// Design Name:     fdma_frame_wr
// Module Name:     fdma_frame_wr
// Description:     FIFO-to-FDMA block writer with fixed ring slots and fault draining.
// Simulations:     See the accompanying verification report.
// Referrences:     spec/fdma_frame_wr_spec.md
// Dependencies:    FWFT FIFO interface and project FDMA interface
// Version:         V1.1
// Revision Date:   2026/11/20
// History:
// Time             Version     Revised by        Contents
// 2026/11/20       V1.0        AI-assisted       Separate state and transaction tasks.
// 2026/11/20       V1.1        AI-assisted       Align columns and document fault completion.
///////////////////////////////////Chinese////////////////////////////////////////
// 版权归属:        用户工程，权利人未指定
// 开发人员:        AI 辅助整理
// 创建日期:        2026年11月20日
// 设计名称:        fdma_frame_wr
// 模块名称:        fdma_frame_wr
// 模块说明:        从 FWFT FIFO 写入 DDR 环形槽，等待应答后才发布正常块。
// 仿真工程:        具体检查范围与结果见随附验证报告。
// 参考资料:        spec/fdma_frame_wr_spec.md
// 依赖文件:        FWFT FIFO 与工程自定义 FDMA 接口
// 当前版本:        V1.1
// 修订日期:        2026年11月20日
// 修订历史:
// 时间             版本        修订人            修订内容
// 2026年11月20日   V1.0        AI 辅助           分离状态跳转与事务动作
// 2026年11月20日   V1.1        AI 辅助           整理列布局，说明反压、补零和发布条件

module fdma_frame_wr #(
    parameter   integer   N_FRAMES       = 1024             , // 环形数据槽数量
    parameter   [31:0]    FRAME_BASE     = 32'h0100_0000    , // 首个数据槽的字节地址
    parameter   integer   FRAME_BEATS    = 6400             , // 复位后的每块 256 bit 拍数
    parameter   integer   STALL_CYCLES   = 333250           , // 在途连续无进展周期上限
    parameter   integer   RUNTIME_CONFIG = 0                , // 非零时允许空闲提交块长度
    parameter   integer   SLOT_BYTES     = FRAME_BEATS * 32 , // 相邻数据槽的固定字节跨度
    parameter   integer   RUNTIME_GEOMETRY = 0               // 非零时配置紧密槽地址和跨度
) (
    // UI 域控制及可选长度配置。
    input                     clk              , // FDMA UI 域时钟
    input                     rstn             , // 低有效同步复位
    input                     source_fault     , // 源缺拍或溢出；故障块不得发布
    input                     cfg_apply        , // FIFO 排空且写端空闲时提交配置
    input       [ 15:0]       cfg_frame_beats  , // 新块长度，单位为 256 bit 拍

    // FWFT FIFO 读端；只有真实数据被 FDMA 接收时才弹出。
    input       [255:0]       fifo_dout        , // 当前队首数据
    input                     fifo_empty       , // FIFO 为空或尚未退出复位
    output                    fifo_rd_en       , // 当前实际数据拍已被 FDMA 接收

    // 完成计数、故障与原有 ILA 状态编码。
    output      [ 31:0]       frame_wr_cnt     , // 已完成且允许主机消费的累计块数
    output                    write_timeout    , // 无进展超时，锁存到复位
    output      [  1:0]       state_debug      , // 0 等块、1 等接单、2 送数、3 等应答

    // FDMA 写端口；请求保持至 busy，数据在 valid && ready 时传输。
    output      [ 31:0]       fdma_waddr       , // 当前槽起始字节地址，事务期间保持
    output                    fdma_wareq       , // 等待 FDMA 接单的持续请求
    output      [ 15:0]       fdma_wsize       , // 本块总拍数
    input                     fdma_wbusy       , // 在途标志，拉低表示写应答收齐
    output      [255:0]       fdma_wdata       , // 当前真实数据或故障补零数据
    output                    fdma_wvalid      , // 当前发送拍有效
    input                     fdma_wready      , // FDMA 本拍接受数据

    // 运行时几何由上层在全部旧数据消费后计算，默认关闭以兼容固定块路径。
    input       [31:0]        cfg_slot_bytes  , // 新槽跨度，等于有效帧字节数
    input       [31:0]        cfg_last_addr   , // 新环最后一槽起始地址
    input       [31:0]        cfg_start_addr   , // 按累计帧序号计算的下一槽地址
    output      [63:0]        produced_total  ,  // 完整累计已提交帧数
    input                    fdma_werror     ,  // 当前事务出现非OKAY写应答
    output                   write_error        // 错误锁存到采集复位
);

    //-------------配置参数区域-------------//
    // 地址按固定槽跨度推进；运行时块长度不改变槽间距。
    localparam  [31:0]    LAST_FRAME_ADDR     = FRAME_BASE + (N_FRAMES - 1) * SLOT_BYTES; // 最后一个槽的起始地址
    localparam  integer   STALL_COUNTER_WIDTH = (STALL_CYCLES < 2) ? 1 : $clog2(STALL_CYCLES); // 至少保留一位看门狗计数

    //-------------状态参数区域-------------//
    // 状态值保持原有 ILA 编码，不能按排版需要重新编号。
    localparam  [1:0]     ST_WAIT_FRAME       = 2'd0; // 等待完整块来源或处理空闲配置
    localparam  [1:0]     ST_WAIT_ACCEPT      = 2'd1; // 请求已发出，等待 busy 接单
    localparam  [1:0]     ST_WRITE_DATA       = 2'd2; // 按 valid/ready 发送指定拍数
    localparam  [1:0]     ST_WAIT_RESPONSE    = 2'd3; // 数据已发完，等待 busy 拉低

    //---------------计数信号---------------//
    // 数据计数只在握手成功后前进；等待周期不消费 FIFO。
    reg       [15:0]                     beat_index          ; // 本块当前待发送拍索引
    reg       [STALL_COUNTER_WIDTH-1:0]  stall_count         ; // 在途连续无进展周期数

    //--------------状态机信号--------------//
    // 下一状态为组合量，不增加事务流水级。
    reg       [1:0]                      state               ; // 当前 FDMA 写阶段
    reg       [1:0]                      state_next          ; // 下一拍写阶段

    //--------------寄存器信号--------------//
    // 长度仅在安全配置提交时改变，补零选择一旦开启就持续到本块结束。
    reg       [31:0]                     active_slot_bytes   ; // 当前槽跨度，完整配置期间保持
    reg       [31:0]                     active_last_addr    ; // 当前环最后一槽地址
    reg       [15:0]                     active_frame_beats  ; // 当前有效的块长度
    reg                                  zero_fill_active    ; // 故障且 FIFO 耗尽后的补零模式
    reg                                  write_error_o       ; // 写应答错误不允许正常发布
    wire                                 response_error      ; // 旧实例未连接时保持旧合同
    assign response_error = fdma_werror === 1'b1;
    assign write_error    = write_error_o;
    always @(posedge clk) begin
        if (!rstn) write_error_o <= 1'b0;
        else if (response_error) write_error_o <= 1'b1;
    end

    //---------------标志信号---------------//
    // 配置、准入与事务进展条件。
    wire                                 cfg_commit          ; // 允许实际提交本拍配置
    wire                                 frame_invalid       ; // 当前块不能作为正常数据发布
    wire                                 can_start_frame     ; // FIFO 有数据且 FDMA 可接受新请求
    wire                                 request_accepted    ; // 请求阶段已被 FDMA 接单
    wire                                 data_accepted       ; // 当前发送拍被 FDMA 接收
    wire                                 frame_write_done    ; // 写应答阶段已经结束
    wire                                 fdma_progress       ; // 本周期发生接单、收数或完成

    //---------------其他信号---------------//
    // 末拍索引随有效长度组合计算。
    wire      [15:0]                     last_beat_index     ; // 当前块最后一拍的零基索引

    //---------------输出信号---------------//
    // 原有寄存输出通过 assign 直接桥接。
    reg       [63:0]                     frame_wr_cnt_o      ; // 累计已发布的正常块数
    reg                                  write_timeout_o     ; // 已锁存的无进展超时
    reg       [31:0]                     fdma_waddr_o        ; // 当前环形槽地址

    //-------------其他信号连线-------------//
    // 运行时配置只在无在途事务且 FIFO 为空时生效。
    assign last_beat_index  = active_frame_beats - 16'd1; // 长度非零时的末拍比较值
    assign cfg_commit       = RUNTIME_CONFIG && cfg_apply && // 仅安全空闲时接受非零且不超出槽容量的新长度
                              (state == ST_WAIT_FRAME) && fifo_empty && !fdma_wbusy &&
                              (cfg_frame_beats != 0) &&
                              (RUNTIME_GEOMETRY ? (cfg_slot_bytes == {11'd0, cfg_frame_beats, 5'd0}) :
                                                  (cfg_frame_beats <= SLOT_BYTES / 32));
    assign frame_invalid    = source_fault || write_timeout_o || write_error_o || response_error;
    assign can_start_frame  = !frame_invalid && !fifo_empty && !fdma_wbusy; // 新请求的准入条件
    assign request_accepted = fdma_wareq && fdma_wbusy;                  // busy 确认已接单
    assign data_accepted    = fdma_wvalid && fdma_wready;                // 发送拍实际被接受
    assign frame_write_done = (state == ST_WAIT_RESPONSE) && !fdma_wbusy; // 应答收齐后才算块完成
    assign fdma_progress    = request_accepted || data_accepted || frame_write_done; // 看门狗清零条件

    //-------------输出信号连线-------------//
    // 请求、长度和发送数据均保持原有组合输出时机。
    assign produced_total   = frame_wr_cnt_o;
    assign frame_wr_cnt     = frame_wr_cnt_o[31:0];          // 已提交正常块的累计游标
    assign write_timeout    = write_timeout_o;         // 持续故障状态
    assign fdma_waddr       = fdma_waddr_o;             // 当前槽起始地址
    assign state_debug      = state;                   // 直接输出原状态编码
    assign fdma_wareq       = state == ST_WAIT_ACCEPT;  // 接单前持续保持请求
    assign fdma_wsize       = active_frame_beats;       // 每个事务期间长度固定
    assign fdma_wvalid      = (state == ST_WRITE_DATA) && (zero_fill_active || !fifo_empty); // 数据阶段有真实 FIFO 数据或已进入补零模式才有效
    assign fdma_wdata       = zero_fill_active ? 256'd0 : fifo_dout; // 补零不读取真实 FIFO 数据
    // 故障可能发生在第一笔请求发出前；此时丢弃残留，避免 STOP 永远等不到 FIFO 空。
    // 已发出的事务仍由数据握手逐拍排空，不能在反压期间提前弹出。
    assign fifo_rd_en       = (data_accepted && !zero_fill_active) ||
                             ((state == ST_WAIT_FRAME) && frame_invalid && !fifo_empty && !fdma_wbusy);

    //--------------状态机区域--------------//
    // 第一段：状态同步更新；保留原复位方式和初始状态。
    always @(posedge clk) begin
        if (!rstn) begin
            state              <= ST_WAIT_FRAME;
        end else begin
            state              <= state_next;
        end
    end

    // 第二段：请求、送数和等应答分别等待各自握手，故障不取消在途事务。
    always @(*) begin
        state_next = state; // 默认保持，所有等待条件均可持续任意多拍
        case (state)
            // 等块：同拍配置提交优先于发起新事务。
            ST_WAIT_FRAME: begin
                if (!cfg_commit && can_start_frame) begin
                    state_next = ST_WAIT_ACCEPT;
                end else begin
                    state_next = ST_WAIT_FRAME;
                end
            end

            // 等接单：长度和地址保持，直到 busy 拉高。
            ST_WAIT_ACCEPT: begin
                if (request_accepted) begin
                    state_next = ST_WRITE_DATA;
                end else begin
                    state_next = ST_WAIT_ACCEPT;
                end
            end

            // 送数：最后一拍必须实际握手成功才能转入应答阶段。
            ST_WRITE_DATA: begin
                if (data_accepted && (beat_index == last_beat_index)) begin
                    state_next = ST_WAIT_RESPONSE;
                end else begin
                    state_next = ST_WRITE_DATA;
                end
            end

            // 等应答：数据发完后继续等待 FDMA 完成全部写应答。
            ST_WAIT_RESPONSE: begin
                if (frame_write_done) begin
                    state_next = ST_WAIT_FRAME;
                end else begin
                    state_next = ST_WAIT_RESPONSE;
                end
            end

            // 非法状态：回到等待新块，不额外修改数据寄存器。
            default: begin
                state_next = ST_WAIT_FRAME;
            end
        endcase
    end

    //-----------状态任务处理区域-----------//
    // 第三段：配置、拍索引、补零选择与完成发布均使用更新前的状态。
    always @(posedge clk) begin
        if (!rstn) begin
            active_slot_bytes  <= SLOT_BYTES;
            active_last_addr   <= LAST_FRAME_ADDR;
            active_frame_beats <= FRAME_BEATS; // 复位恢复默认长度
            fdma_waddr_o       <= FRAME_BASE;  // 从首个环形槽开始
            beat_index         <= 16'd0;       // 第一拍索引为零
            frame_wr_cnt_o     <= 32'd0;       // 复位清除累计完成游标
            zero_fill_active   <= 1'b0;        // 默认发送真实 FIFO 数据
        end else begin
            case (state)
                // 每个新事务开始前清除块内进度；正常停启不清除累计地址和游标。
                ST_WAIT_FRAME: begin
                    beat_index       <= 16'd0;
                    zero_fill_active <= 1'b0;
                    if (cfg_commit) begin
                        active_frame_beats <= cfg_frame_beats;
                        if (RUNTIME_GEOMETRY != 0) begin
                            active_slot_bytes <= cfg_slot_bytes;
                            active_last_addr  <= cfg_last_addr;
                            fdma_waddr_o      <= cfg_start_addr;
                        end
                    end
                end

                // 地址和长度已经稳定，等待接单期间不改变块内数据状态。
                ST_WAIT_ACCEPT: begin
                end

                // 故障先消耗 FIFO 剩余数据，耗尽后补零完成已承诺的总拍数。
                ST_WRITE_DATA: begin
                    if (frame_invalid && fifo_empty) begin
                        zero_fill_active   <= 1'b1; // 补零一旦开启，本块内不再切回真实数据
                    end
                    if (data_accepted && (beat_index != last_beat_index)) begin
                        beat_index         <= beat_index + 1'b1; // 反压或空 FIFO 时索引保持
                    end
                end

                // 只有正常块且应答收齐才发布；故障块不增加游标、不推进槽地址。
                ST_WAIT_RESPONSE: begin
                    if (frame_write_done && !frame_invalid && !zero_fill_active) begin
                        frame_wr_cnt_o     <= frame_wr_cnt_o + 1'b1;
                        if (fdma_waddr_o == active_last_addr) begin
                            fdma_waddr_o <= FRAME_BASE;                  // 末槽完成后回卷
                        end else begin
                            fdma_waddr_o <= fdma_waddr_o + active_slot_bytes; // 其他槽按固定跨度推进
                        end
                    end
                end

                // 异常状态仅由状态过程恢复，数据寄存器保持原值。
                default: begin
                end
            endcase
        end
    end

    // 看门狗：统计连续无进展的在途周期，超时锁存但不撤销已发出的事务。
    always @(posedge clk) begin
        if (!rstn) begin
            stall_count        <= 0;
            write_timeout_o    <= 1'b0;
        end else if ((state == ST_WAIT_FRAME) || fdma_progress) begin
            stall_count        <= 0; // 空闲或任意有效进展都会重新计时
        end else if (!write_timeout_o) begin
            if (stall_count == STALL_CYCLES - 1) begin
                write_timeout_o <= 1'b1; // 故障保持到复位
            end else begin
                stall_count     <= stall_count + 1'b1;
            end
        end
    end

    //-------------参数检查区域-------------//
    // synthesis translate_off
    // 仿真检查槽几何、地址范围与看门狗周期，保留原有有效参数范围。
    initial begin
        if (FRAME_BEATS < 1 || FRAME_BEATS > 65535 || N_FRAMES < 1 ||
            STALL_CYCLES < 1 || FRAME_BASE[4:0] != 0 ||
            SLOT_BYTES < FRAME_BEATS * 32 || SLOT_BYTES % 32 != 0 ||
            (64'd0 + FRAME_BASE + (64'd1 * SLOT_BYTES * N_FRAMES) > 64'h1_0000_0000)) begin
            $fatal(1, "Invalid FDMA frame geometry or watchdog setting");
        end
    end
    // synthesis translate_on

endmodule
