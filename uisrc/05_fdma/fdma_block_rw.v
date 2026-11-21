`timescale 1ns / 1ps
/*******************************FMC_DAQ500M*******************************
* File Name : fdma_block_rw.v
* Description:
*   ui_FDMA(米联客自研 AXI-FAST DMA)的"写一块 / 读一块"驱动。
*
*   设计目的:
*     1) 把 ui_FDMA 那套"反直觉"的握手(ready 依赖 valid)包装成标准 AXI-Stream;
*     2) 读通道增加一个很小的 FWFT FIFO, 让下游可以按标准 valid/ready 消费,
*        不需要"提前把 rready 拉高";
*     3) 写完成以 fdma_wbusy 落下为准(v5.1 及打过补丁的版本都适用,
*        补丁版会在所有 AXI 写响应 B 返回后才落下 busy, 更安全)。
*
*   一次传输的节奏:
*     wr_start(单拍) + wr_addr + wr_beats  ->  wr_busy 拉高
*        ... 源端按 s_valid/s_ready 送入 wr_beats 拍数据 ...
*     wr_done(单拍)  ->  wr_busy 落下
*
*     rd_start(单拍) + rd_addr + rd_beats  ->  rd_busy 拉高
*        ... 从 m_valid/m_ready 取出 rd_beats 拍数据 ...
*     rd_done(单拍)  ->  rd_busy 落下
*
*   约束:
*     - wr_addr / rd_addr 必须 32 字节对齐(低 5 位为 0), 驱动内部会强制对齐;
*     - wr_beats / rd_beats 为 1~65535, 内部自动拆成 <=128 拍且不跨 4KB 的 burst;
*     - 同一时刻只能有一路(写或读)在跑, 若需要并发请例化两份;
*     - clk / rstn 必须与 ui_FDMA 的 M_AXI_ACLK / M_AXI_ARESETN 同源。
*************************************************************************/
module fdma_block_rw #(
    parameter integer AXI_ADDR_W  = 32,          // 地址位宽, 与 ui_FDMA 的 M_AXI_ADDR_WIDTH 一致
    parameter integer AXI_DATA_W  = 256,         // 数据位宽, 与 ui_FDMA 的 M_AXI_DATA_WIDTH 一致
    parameter integer RD_FIFO_AW  = 3            // 读侧 FIFO 深度 = 2**RD_FIFO_AW 拍
)(
    input  wire                    clk,
    input  wire                    rstn,

    //----------------------- 写命令 -----------------------
    input  wire                    wr_start,      // 单拍脉冲
    input  wire [AXI_ADDR_W-1:0]   wr_addr,       // 32 字节对齐
    input  wire [15:0]             wr_beats,      // 本次写入拍数
    output wire                    wr_busy,
    output reg                     wr_done,       // 单拍脉冲

    //----------------------- 写数据流(标准 AXI-Stream) -----------------------
    input  wire [AXI_DATA_W-1:0]   s_data,
    input  wire                    s_valid,
    output wire                    s_ready,

    //----------------------- 读命令 -----------------------
    input  wire                    rd_start,      // 单拍脉冲
    input  wire [AXI_ADDR_W-1:0]   rd_addr,       // 32 字节对齐
    input  wire [15:0]             rd_beats,      // 本次读出拍数
    output wire                    rd_busy,
    output reg                     rd_done,       // 单拍脉冲

    //----------------------- 读数据流(标准 AXI-Stream) -----------------------
    output wire [AXI_DATA_W-1:0]   m_data,
    output wire                    m_valid,
    input  wire                    m_ready,

    //----------------------- ui_FDMA 用户侧 -----------------------
    output wire [AXI_ADDR_W-1:0]   fdma_waddr,
    output reg                     fdma_wareq,
    output wire [15:0]             fdma_wsize,
    input  wire                    fdma_wbusy,
    output wire [AXI_DATA_W-1:0]   fdma_wdata,
    output wire                    fdma_wvalid,
    input  wire                    fdma_wready,

    output wire [AXI_ADDR_W-1:0]   fdma_raddr,
    output reg                     fdma_rareq,
    output wire [15:0]             fdma_rsize,
    input  wire                    fdma_rbusy,
    input  wire [AXI_DATA_W-1:0]   fdma_rdata,
    input  wire                    fdma_rvalid,
    output wire                    fdma_rready
);

    //==================================================================
    // 写通道
    //==================================================================
    localparam [1:0] W_IDLE = 2'd0,
                     W_REQ  = 2'd1,   // 已发 wareq, 等 wbusy 起来
                     W_DATA = 2'd2;   // 送数据, 等 wbusy 落下

    reg  [1:0]              w_st;
    reg  [AXI_ADDR_W-1:0]   w_addr_r;
    reg  [15:0]             w_size_r;

    assign fdma_waddr  = w_addr_r;
    assign fdma_wsize  = w_size_r;
    assign fdma_wdata  = s_data;
    assign s_ready     = fdma_wready;                       // FDMA 真正吃掉一拍时给 ready
    assign fdma_wvalid = (w_st == W_DATA) && s_valid;       // 先给 valid, 不能等 ready
    assign wr_busy     = (w_st != W_IDLE);

    always @(posedge clk) begin
        if (!rstn) begin
            w_st       <= W_IDLE;
            w_addr_r   <= {AXI_ADDR_W{1'b0}};
            w_size_r   <= 16'd0;
            fdma_wareq <= 1'b0;
            wr_done    <= 1'b0;
        end
        else begin
            wr_done <= 1'b0;
            case (w_st)
            W_IDLE: begin
                if (wr_start && (wr_beats != 16'd0)) begin
                    w_addr_r   <= {wr_addr[AXI_ADDR_W-1:5], 5'b0};   // 强制 32B 对齐
                    w_size_r   <= wr_beats;
                    fdma_wareq <= 1'b1;
                    w_st       <= W_REQ;
                end
            end
            W_REQ: begin
                if (fdma_wbusy) begin            // FDMA 已锁存本次传输
                    fdma_wareq <= 1'b0;
                    w_st       <= W_DATA;
                end
            end
            W_DATA: begin
                if (!fdma_wbusy) begin           // 数据全部送完(补丁版: B 响应也回来了)
                    wr_done <= 1'b1;
                    w_st    <= W_IDLE;
                end
            end
            default: w_st <= W_IDLE;
            endcase
        end
    end

    //==================================================================
    // 读通道 + 解耦 FIFO
    //==================================================================
    localparam [1:0] R_IDLE = 2'd0,
                     R_REQ  = 2'd1,
                     R_DATA = 2'd2;

    reg  [1:0]              r_st;
    reg  [AXI_ADDR_W-1:0]   r_addr_r;
    reg  [15:0]             r_size_r;
    reg  [15:0]             r_left;          // AXI 侧还剩多少拍没收到

    // FIFO 指针/计数
    reg  [AXI_DATA_W-1:0]   fifo_mem [0:(1<<RD_FIFO_AW)-1];
    reg  [RD_FIFO_AW-1:0]   fifo_wp, fifo_rp;
    reg  [RD_FIFO_AW:0]     fifo_cnt;

    wire fifo_empty = (fifo_cnt == 0);
    wire fifo_full  = (fifo_cnt == (1 << RD_FIFO_AW));
    wire fifo_push  = fdma_rvalid && !fifo_full;
    wire fifo_pop   = (!fifo_empty) && m_ready;

    assign fdma_raddr  = r_addr_r;
    assign fdma_rsize  = r_size_r;
    assign fdma_rready = (r_st == R_DATA) && !fifo_full;    // 提前拉高, 不能等 rvalid
    assign rd_busy     = (r_st != R_IDLE);
    assign m_data      = fifo_mem[fifo_rp];
    assign m_valid     = !fifo_empty;

    always @(posedge clk) begin
        if (!rstn) begin
            r_st       <= R_IDLE;
            r_addr_r   <= {AXI_ADDR_W{1'b0}};
            r_size_r   <= 16'd0;
            r_left     <= 16'd0;
            fdma_rareq <= 1'b0;
            rd_done    <= 1'b0;
            fifo_wp    <= {RD_FIFO_AW{1'b0}};
            fifo_rp    <= {RD_FIFO_AW{1'b0}};
            fifo_cnt   <= {(RD_FIFO_AW+1){1'b0}};
        end
        else begin
            rd_done <= 1'b0;

            // ---- 命令 / 状态机 ----
            case (r_st)
            R_IDLE: begin
                if (rd_start && (rd_beats != 16'd0)) begin
                    r_addr_r   <= {rd_addr[AXI_ADDR_W-1:5], 5'b0};
                    r_size_r   <= rd_beats;
                    r_left     <= rd_beats;
                    fdma_rareq <= 1'b1;
                    r_st       <= R_REQ;
                end
            end
            R_REQ: begin
                if (fdma_rbusy) begin
                    fdma_rareq <= 1'b0;
                    r_st       <= R_DATA;
                end
            end
            R_DATA: begin
                if (fifo_push)
                    r_left <= r_left - 16'd1;
                if ((r_left == 16'd0) && !fdma_rbusy) begin
                    rd_done <= 1'b1;
                    r_st    <= R_IDLE;
                end
            end
            default: r_st <= R_IDLE;
            endcase

            // ---- FIFO ----
            if (fifo_push)
                fifo_mem[fifo_wp] <= fdma_rdata;
            if (fifo_push) fifo_wp <= fifo_wp + 1'b1;
            if (fifo_pop)  fifo_rp <= fifo_rp + 1'b1;

            case ({fifo_push, fifo_pop})
                2'b10:   fifo_cnt <= fifo_cnt + 1'b1;
                2'b01:   fifo_cnt <= fifo_cnt - 1'b1;
                default: fifo_cnt <= fifo_cnt;
            endcase
        end
    end

endmodule
