`timescale 1ns / 1ps

////////////////////////////////////English///////////////////////////////////////
// Company:         User project; owner unspecified
// Engineer:        AI-assisted RTL refactor
// Create Date:     2026/11/20
// Design Name:     fdma_write_arbiter
// Module Name:     fdma_write_arbiter
// Description:     Non-preemptive FDMA write arbitration; metadata wins at boundaries.
// Simulations:     See the accompanying verification report.
// Referrences:     spec/fdma_write_arbiter_spec.md
// Dependencies:    None
// Version:         V1.1
// Revision Date:   2026/11/20
// History:
// Time             Version     Revised by        Contents
// 2026/11/20       V1.0        AI-assisted       Separate ownership and progress logic.
// 2026/11/20       V1.1        AI-assisted       Align interfaces and clarify transaction release.
///////////////////////////////////Chinese////////////////////////////////////////
// 版权归属:        用户工程，权利人未指定
// 开发人员:        AI 辅助整理
// 创建日期:        2026年11月20日
// 设计名称:        fdma_write_arbiter
// 模块名称:        fdma_write_arbiter
// 模块说明:        数据块和元数据共享写端口；只在事务边界仲裁。
// 仿真工程:        具体检查范围与结果见随附验证报告。
// 参考资料:        spec/fdma_write_arbiter_spec.md
// 依赖文件:        无子模块
// 当前版本:        V1.1
// 修订日期:        2026年11月20日
// 修订历史:
// 时间             版本        修订人            修订内容
// 2026年11月20日   V1.0        AI 辅助           分离拥有者状态与事务进度
// 2026年11月20日   V1.1        AI 辅助           整理接口列布局，说明授权与释放条件

module fdma_write_arbiter (
    // 公共 UI 时钟与同步复位。
    input                     clk          , // FDMA UI 域时钟
    input                     rstn         , // 低有效同步复位

    // 数据块写通道。
    input       [ 31:0]       data_waddr   , // 数据块起始字节地址
    input       [ 15:0]       data_wsize   , // 数据块长度，单位为 256 bit 拍
    input                     data_wareq   , // 数据块写请求，等待授权和 FDMA 接单
    input       [255:0]       data_wdata   , // 数据块当前发送拍
    input                     data_wvalid  , // 数据块当前拍有效
    output                    data_wbusy   , // 仅数据通道拥有端口时回传 busy
    output                    data_wready  , // FDMA 接受当前数据块拍的许可，未授权时拉低

    // 元数据写通道；每个事务固定发送一个数据拍。
    input       [ 31:0]       meta_waddr   , // ACK 初始化或状态邮箱字节地址
    input                     meta_wareq   , // 元数据请求；无主时优先于数据块
    input       [255:0]       meta_wdata   , // 元数据邮箱的一拍内容
    input                     meta_wvalid  , // 元数据当前拍有效
    output                    meta_wbusy   , // 仅元数据拥有端口时回传 busy
    output                    meta_wready  , // 元数据一拍载荷被接收的许可，等待授权时无效

    // 共享 FDMA 写端口；整个事务的地址、数据和反馈使用同一个拥有者。
    output      [ 31:0]       fdma_waddr   , // 当前拥有者提供的写地址
    output      [ 15:0]       fdma_wsize   , // 数据块长度或元数据固定一拍
    output                    fdma_wareq   , // 当前获授权通道的写请求
    output      [255:0]       fdma_wdata   , // 当前获授权通道的数据总线
    output                    fdma_wvalid  , // 当前获授权通道的数据有效
    input                     fdma_wbusy   , // 共享写事务进行中
    input                     fdma_wready , // 共享写数据接收许可
    input                     fdma_werror , // 共享事务写应答错误
    output                    data_werror , // 数据拥有者的错误反馈
    output                    meta_werror   // 元数据拥有者的错误反馈
);

    //-------------状态参数区域-------------//
    // 保留 NONE / DATA / META 的原编码。
    localparam  [1:0]     NONE = 0; // 当前没有通道拥有写端口
    localparam  [1:0]     DATA = 1; // 数据块通道独占整个写事务
    localparam  [1:0]     META = 2; // 元数据通道独占整个写事务

    //--------------状态机信号--------------//
    // 拥有者在空闲时选定，写事务完成后才释放。
    reg       [1:0]     owner       ; // 当前端口拥有者
    reg       [1:0]     owner_next  ; // 下一拍的拥有者

    //---------------标志信号---------------//
    // 不能把请求尚未接单时的 busy=0 误判为事务完成。
    reg                 busy_seen   ; // 当前事务已经观察到 busy=1

    //-------------输出信号连线-------------//
    // NONE 时地址与数据仍保留原来的数据通道旁路值，有效信号负责屏蔽。
    assign fdma_waddr  = (owner == META) ? meta_waddr : data_waddr; // 地址随拥有者选择
    assign fdma_wsize  = (owner == META) ? 16'd1 : data_wsize;      // 元数据固定单拍
    assign fdma_wareq  = (owner == META) ? meta_wareq : // 请求只来自当前拥有者，NONE 状态对外屏蔽
                        (owner == DATA) && data_wareq;             // 未授权通道不能发起请求
    assign fdma_wdata  = (owner == META) ? meta_wdata : data_wdata; // 数据和地址采用相同选择
    assign fdma_wvalid = (owner == META) ? meta_wvalid : // 当前拥有者驱动数据有效，未授权通道不能推进
                        (owner == DATA) && data_wvalid;            // 有效指示只来自当前拥有者

    // busy/ready 仅反馈给本次事务拥有者，避免两个上游同时推进。
    assign data_wbusy  = (owner == DATA) && fdma_wbusy;  // 数据块事务进度
    assign data_wready = (owner == DATA) && fdma_wready; // 数据块拍接收许可
    assign meta_wbusy  = (owner == META) && fdma_wbusy;  // 元数据事务进度
    assign meta_wready = (owner == META) && fdma_wready; // 元数据拍接收许可
    // 接单前屏蔽上一事务保留的错误；接单后到释放拥有权均覆盖，包括最后B。
    assign data_werror = (owner == DATA) && (busy_seen || fdma_wbusy) && (fdma_werror === 1'b1);
    assign meta_werror = (owner == META) && (busy_seen || fdma_wbusy) && (fdma_werror === 1'b1);

    //--------------状态机区域--------------//
    // 第一段：同步保存端口拥有者。
    always @(posedge clk) begin
        if (!rstn) begin
            owner     <= NONE;       // 复位释放所有通道
        end else begin
            owner     <= owner_next; // 装载仲裁或释放结果
        end
    end

    // 第二段：仅在 NONE 仲裁；已授权事务不得被新元数据请求抢占。
    always @(*) begin
        owner_next = owner; // 请求、数据或应答等待期间持续保留拥有权
        case (owner)
            // 无主：同时请求时选择元数据。
            NONE: begin
                if (meta_wareq) begin
                    owner_next = META;
                end else if (data_wareq) begin
                    owner_next = DATA;
                end else begin
                    owner_next = NONE;
                end
            end

            // 有主及原有异常编码路径：见过 busy 高后，等其拉低再释放。
            default: begin
                if (busy_seen && !fdma_wbusy) begin
                    owner_next = NONE;
                end
            end
        endcase
    end

    //-----------状态任务处理区域-----------//
    // 第三段：记录一次完整的 busy 高到低过程，保留原有释放时机。
    always @(posedge clk) begin
        if (!rstn) begin
            busy_seen <= 1'b0; // 复位后尚无被 FDMA 接受的事务
        end else if (owner == NONE) begin
            busy_seen <= 1'b0; // 新拥有者选定前清除上一事务记录
        end else begin
            if (fdma_wbusy) begin
                busy_seen <= 1'b1; // FDMA 已接单
            end
            if (busy_seen && !fdma_wbusy) begin
                busy_seen <= 1'b0; // 应答收尾完成，与拥有权释放同步清除
            end
        end
    end

endmodule
