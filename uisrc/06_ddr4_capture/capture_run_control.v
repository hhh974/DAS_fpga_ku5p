`timescale 1ns / 1ps

////////////////////////////////////English///////////////////////////////////////
// Company:         User project; owner unspecified
// Engineer:        AI-assisted RTL refactor
// Create Date:     2026/11/20
// Design Name:     capture_run_control
// Module Name:     capture_run_control
// Description:     Host START/STOP control with drain confirmation and queued restart.
// Simulations:     See the accompanying verification report.
// Referrences:     spec/capture_run_control_spec.md
// Dependencies:    xpm_cdc_single
// Version:         V1.1
// Revision Date:   2026/11/20
// History:
// Time             Version     Revised by        Contents
// 2026/11/20       V1.0        AI-assisted       Separate state and task logic.
// 2026/11/20       V1.1        AI-assisted       Align columns and clarify drain behavior.
///////////////////////////////////Chinese////////////////////////////////////////
// 版权归属:        用户工程，权利人未指定
// 开发人员:        AI 辅助整理
// 创建日期:        2026年11月20日
// 设计名称:        capture_run_control
// 模块名称:        capture_run_control
// 模块说明:        主机启停控制；排空期间暂存启动，确认空闲后再执行。
// 仿真工程:        具体检查范围与结果见随附验证报告。
// 参考资料:        spec/capture_run_control_spec.md
// 依赖文件:        xpm_cdc_single
// 当前版本:        V1.1
// 修订日期:        2026年11月20日
// 修订历史:
// 时间             版本        修订人            修订内容
// 2026年11月20日   V1.0        AI 辅助           分离状态寄存、跳转与任务逻辑
// 2026年11月20日   V1.1        AI 辅助           统一列布局，说明等待和启动暂存优先级

module capture_run_control (
    // 主机域命令；STOP 与 START 同拍时，STOP 优先。
    input                     host_clk       , // 主机命令采样时钟
    input                     host_rstn      , // 主机域低有效同步复位
    input                     start_command  , // 启动命令；排空期间合并暂存
    input                     stop_command   , // 停止命令；撤销运行并重新计时

    // DDR UI 域空闲反馈。
    input                     ui_clk         , // 空闲反馈源时钟
    input                     idle_ui        , // UI 域采集、FIFO 与写入均已空闲
    output                    run_request     // 运行请求电平；排空完成前保持撤销
);

    //-------------配置参数区域-------------//
    // 固定等待只屏蔽 STOP 后的早期空闲反馈，不承担超时退出。
    localparam  [3:0]     DRAIN_SETTLE_LAST = 4'd15; // 计数饱和后，从 STOP 后第十六拍起检查空闲

    //-------------状态参数区域-------------//
    // 状态编码与现有调试观测保持一致。
    localparam  [1:0]     ST_IDLE           = 2'd0; // 已停止，等待新的启动命令
    localparam  [1:0]     ST_RUNNING        = 2'd1; // 已发出运行请求，等待停止命令
    localparam  [1:0]     ST_DRAINING       = 2'd2; // 请求已撤销，等待数据通路排空

    //---------------计数信号---------------//
    // STOP 清零；计至终值后保持，idle_ui 长期不成立也不会回卷。
    reg       [3:0]     cnt_drain_settle      ; // 主机域固定等待计数

    //--------------状态机信号--------------//
    // 状态寄存与组合跳转各有独立驱动过程。
    reg       [1:0]     state_current         ; // 当前启停控制阶段
    reg       [1:0]     state_next            ; // 本拍命令与排空反馈决定的下一阶段

    //--------------寄存器信号--------------//
    // 多次 START 合并成一个待执行请求，不累计启动次数。
    reg                 reg_queued_start      ; // 排空期间收到的启动请求

    //---------------标志信号---------------//
    // 两级同步后的空闲电平与本域等待条件。
    wire                flag_idle_host        ; // UI 域空闲反馈同步到 host_clk 后的电平
    wire                flag_drain_settled    ; // 固定等待已经完成
    wire                flag_restart_pending  ; // 暂存 START 或排空结束当拍的 START
    wire                flag_drain_complete   ; // 等待完成且已收到真实空闲反馈

    //---------------输出信号---------------//
    // 内部寄存器直接桥接输出，不增加响应延迟。
    reg                 run_request_o         ; // 对采集链持续输出的运行请求

    //-------------其他信号连线-------------//
    // 本拍 START 必须直接参与判断，不能只读取尚未更新的暂存寄存器。
    assign flag_drain_settled   = (cnt_drain_settle == DRAIN_SETTLE_LAST); // 固定等待计数已经饱和
    assign flag_restart_pending = reg_queued_start | start_command;       // 合并旧暂存与本拍命令
    assign flag_drain_complete  = flag_drain_settled & flag_idle_host;     // 两项均满足才允许结束排空

    //-------------输出信号连线-------------//
    // 保留顶层接口及原有寄存器到输出的直接连接。
    assign run_request          = run_request_o; // 主机域运行请求，不附加组合门控

    //--------------状态机区域--------------//
    // 第一段：低有效同步复位；正常运行只装载组合计算的下一状态。
    always @(posedge host_clk) begin
        if (host_rstn == 1'b0) begin
            state_current    <= ST_IDLE;    // 复位后等待显式启动
        end else begin
            state_current    <= state_next; // 保留原有状态更新时刻
        end
    end

    // 第二段：STOP 对任何状态均有最高命令优先级。
    always @(*) begin
        state_next = state_current; // 无跳转时保持，覆盖所有组合路径
        if (stop_command == 1'b1) begin
            state_next = ST_DRAINING; // 重复 STOP 也重新进入排空等待
        end else begin
            case (state_current)
                // 空闲：只处理当前拍的 START。
                ST_IDLE: begin
                    if (start_command == 1'b1) begin
                        state_next = ST_RUNNING;
                    end else begin
                        state_next = ST_IDLE;
                    end
                end

                // 运行：重复 START 不改变当前阶段。
                ST_RUNNING: begin
                    state_next = ST_RUNNING;
                end

                // 排空：固定等待与真实空闲缺一不可，没有超时强制退出。
                ST_DRAINING: begin
                    if (flag_drain_complete == 1'b1) begin
                        if (flag_restart_pending == 1'b1) begin
                            state_next = ST_RUNNING;
                        end else begin
                            state_next = ST_IDLE;
                        end
                    end else begin
                        state_next = ST_DRAINING;
                    end
                end

                // 非法状态：恢复到停止阶段。
                default: begin
                    state_next = ST_IDLE;
                end
            endcase
        end
    end

    //-----------状态任务处理区域-----------//
    // 第三段：按更新前的状态处理输出、START 暂存与等待计数。
    // 保留同拍赋值顺序：排空完成分支清除暂存，优先于上方捕获 START。
    always @(posedge host_clk) begin
        if (host_rstn == 1'b0) begin
            run_request_o    <= 1'b0; // 复位立即在本采样沿撤销请求
            reg_queued_start <= 1'b0; // 清除未执行的启动命令
            cnt_drain_settle <= 4'd0; // 清除固定等待进度
        end else if (stop_command == 1'b1) begin
            run_request_o    <= 1'b0; // STOP 先撤销运行，当前块由采集链自行收尾
            reg_queued_start <= 1'b0; // STOP 覆盖同拍 START 和先前暂存
            cnt_drain_settle <= 4'd0; // 持续或重复 STOP 会重新开始等待
        end else begin
            case (state_current)
                // 空闲：仅更新运行输出，其余寄存器保持原值。
                ST_IDLE: begin
                    if (start_command == 1'b1) begin
                        run_request_o    <= 1'b1;
                    end else begin
                        run_request_o    <= run_request_o;
                    end
                end

                // 运行：请求持续有效，直到收到 STOP。
                ST_RUNNING: begin
                    run_request_o <= run_request_o;
                end

                // 排空：先累计固定等待，再用同步空闲决定是否重启。
                ST_DRAINING: begin
                    if (start_command == 1'b1) begin
                        reg_queued_start <= 1'b1;             // 等待期间记录一次重启意图
                    end else begin
                        reg_queued_start <= reg_queued_start; // 保持已收到的启动请求
                    end
                    if (flag_drain_settled == 1'b0) begin
                        cnt_drain_settle <= cnt_drain_settle + 1'b1;
                    end else if (flag_idle_host == 1'b1) begin
                        run_request_o    <= flag_restart_pending; // 兼顾排空完成当拍的新 START
                        reg_queued_start <= 1'b0;                 // 本次暂存已消费
                    end else begin
                        cnt_drain_settle <= cnt_drain_settle; // 计数饱和；空闲未到则继续等待
                    end
                end

                // 非法状态：同步撤销运行，其他数据寄存器按原约定保持。
                default: begin
                    run_request_o <= 1'b0;
                end
            endcase
        end
    end

    //------------模块实例化区域------------//
    // 空闲电平从 UI 域跨到主机域，保留两级同步和原初始化参数。
    xpm_cdc_single #( // 单比特空闲反馈同步器
        .DEST_SYNC_FF   (2 ), // 目的域同步级数
        .INIT_SYNC_FF   (1 ), // 保留原同步寄存器初始化设置
        .SRC_INPUT_REG  (0 ) // 源端不增加寄存一级
    )
    // 同步真实空闲反馈，供主机域安全重启判定。
    Idle_Cdc_Inst (
        .src_clk   (ui_clk         ), // XPM 源时钟端沿用 UI 时钟连接
        .src_in    (idle_ui        ), // 采集写入链的真实空闲电平
        .dest_clk  (host_clk       ), // 主机命令时钟
        .dest_out  (flag_idle_host ) // 本域排空判定使用的同步反馈
    );

endmodule
