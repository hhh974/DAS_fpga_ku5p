`timescale 1ns / 1ps
/*******************************FMC_DAQ500M*******************************
* File Name : frame_wr_verify.v
* Description:
*   帧写 + 读回自检。
*
*   CHECK_SRC 三种模式：
*     0 = 只写不校验（纯采集，逻辑最省）
*     1 = 影子比对：写的同时把前 VER_BEATS 拍存进片内 BRAM，读完比对。
*         用于【真实 ADC 数据】——数据没有标准答案，只能和影子比。
*         代价：VER_BEATS × 256bit 的 BRAM（1024 拍 ≈ 8 个 RAMB36）。
*     2 = 图案比对：期望值由"点数序号"直接算出来，不需要 BRAM。
*         用于【上板自检】——配合 polar_pat_gen（每帧从 0 重新计数）：
*             第 b 拍第 i 个点 = { ~(b*8+i)[15:0], (b*8+i)[15:0] }
*         它比影子比对更强：连"打包顺序错了"也能抓出来。
*
*   时序（一帧 200 µs 周期里）:
*     0 ~ 102.4 µs   采集 + 边写 DDR4（模式 1 还边存影子）
*     102.4 µs       帧写完(wbusy 落下, 且 B 响应已回)
*     +几 µs         读回 VER_BEATS 拍并比对
*     200 µs         下一帧开始
*************************************************************************/
module frame_wr_verify #(
    parameter integer AXI_ADDR_W  = 32,
    parameter integer N_FRAMES    = 1024,
    parameter [31:0]  FRAME_BASE  = 32'h0100_0000,
    parameter integer FRAME_BYTES = 204800,
    parameter integer FRAME_BEATS = 6400,
    parameter integer VER_BEATS   = 1024,       // 校验多少拍（<= FRAME_BEATS）
    parameter integer CHECK_SRC   = 1           // 0=不校验 1=影子 2=图案
)(
    input  wire                    clk,
    input  wire                    rstn,
    input  wire                    enable,

    //---- 异步 FIFO 读侧（FWFT）----
    input  wire [255:0]            fifo_dout,
    input  wire                    fifo_empty,
    output wire                    fifo_rd_en,

    //---- 状态 ----
    output reg  [31:0]             frame_wr_cnt,
    output reg  [31:0]             chk_ok_frames,
    output reg  [31:0]             chk_bad_frames,
    output reg  [31:0]             chk_err_beats,
    output reg  [15:0]             first_err_idx,
    output reg  [255:0]            first_err_exp,
    output reg  [255:0]            first_err_got,
    output wire                    busy,
    output wire [2:0]              st_dbg,
    output reg  [31:0]             rd_err_cnt,     // 读回拍数 != VER_BEATS 的帧数
    output reg  [31:0]             rd_to_cnt,      // 读回超时次数

    //---- ui_FDMA 写侧 ----
    output wire [AXI_ADDR_W-1:0]   fdma_waddr,
    output reg                     fdma_wareq,
    output wire [15:0]             fdma_wsize,
    input  wire                    fdma_wbusy,
    output wire [255:0]            fdma_wdata,
    output wire                    fdma_wvalid,
    input  wire                    fdma_wready,

    //---- ui_FDMA 读侧 ----
    output wire [AXI_ADDR_W-1:0]   fdma_raddr,
    output reg                     fdma_rareq,
    output wire [15:0]             fdma_rsize,
    input  wire                    fdma_rbusy,
    input  wire [255:0]            fdma_rdata,
    input  wire                    fdma_rvalid,
    output wire                    fdma_rready
);

    localparam [2:0] S_IDLE  = 3'd0,
                     S_WREQ  = 3'd1,
                     S_WDATA = 3'd2,
                     S_WDONE = 3'd3,
                     S_RREQ  = 3'd4,
                     S_RDATA = 3'd5;

    localparam [15:0] FRAME_BEATS16 = FRAME_BEATS;
    localparam [15:0] VER_BEATS16   = VER_BEATS;
    localparam integer IDXW = (VER_BEATS <= 2) ? 1 : $clog2(VER_BEATS);

    reg  [2:0]              st;
    reg  [15:0]             wr_cnt;
    reg  [15:0]             rd_idx;
    reg  [17:0]             rd_to_tmr;      // 读回超时计时器

    // 正常读回 1024 拍约 15 us（~5000 周期 @333 MHz），这里给 200 us 的宽松上限
    localparam [17:0] RD_TIMEOUT = 18'd65536;
    reg  [AXI_ADDR_W-1:0]   cur_addr;
    reg  [255:0]            shadow [0:VER_BEATS-1];

    // 读回比对用的流水线
    reg  [255:0]            sh_q;          // 影子数据（BRAM 寄存输出）
    reg  [255:0]            pat_d;         // 图案期望值（与 rdata_d 同拍锁存）
    reg  [255:0]            rdata_d;       // 读回数据（延后一拍对齐）
    reg                     rvalid_d;
    reg  [15:0]             cmp_idx;
    reg                     frame_err;

    wire pop = (st == S_WDATA) && fdma_wready && (!fifo_empty);

    assign fifo_rd_en  = pop;
    assign fdma_wdata  = fifo_dout;
    assign fdma_wvalid = (st == S_WDATA) && (!fifo_empty);
    assign fdma_waddr  = cur_addr;
    assign fdma_raddr  = cur_addr;
    assign fdma_wsize  = FRAME_BEATS16;
    assign fdma_rsize  = VER_BEATS16;
    assign fdma_rready = (st == S_RDATA);
    assign busy        = (st != S_IDLE);
    assign st_dbg      = st;

    //------------------------------------------------------------------
    // 期望值：模式 1 用影子，模式 2 用序号算出来的图案
    //------------------------------------------------------------------
    wire [15:0] pk0 = rd_idx * 16'd8;
    wire [15:0] pk1 = pk0 + 16'd1;
    wire [15:0] pk2 = pk0 + 16'd2;
    wire [15:0] pk3 = pk0 + 16'd3;
    wire [15:0] pk4 = pk0 + 16'd4;
    wire [15:0] pk5 = pk0 + 16'd5;
    wire [15:0] pk6 = pk0 + 16'd6;
    wire [15:0] pk7 = pk0 + 16'd7;

    wire [255:0] pat_word = { {~pk7, pk7}, {~pk6, pk6}, {~pk5, pk5}, {~pk4, pk4},
                              {~pk3, pk3}, {~pk2, pk2}, {~pk1, pk1}, {~pk0, pk0} };

    wire [255:0] exp_word = (CHECK_SRC == 2) ? pat_d : sh_q;

    wire r_beat  = fdma_rvalid && fdma_rready;
    wire cmp_bad = rvalid_d && (rdata_d !== exp_word);

    always @(posedge clk) begin
        if (!rstn) begin
            st            <= S_IDLE;
            wr_cnt        <= 16'd0;
            rd_idx        <= 16'd0;
            cur_addr      <= {AXI_ADDR_W{1'b0}};
            fdma_wareq    <= 1'b0;
            fdma_rareq    <= 1'b0;
            frame_wr_cnt  <= 32'd0;
            chk_ok_frames <= 32'd0;
            chk_bad_frames<= 32'd0;
            chk_err_beats <= 32'd0;
            first_err_idx <= 16'd0;
            first_err_exp <= 256'd0;
            first_err_got <= 256'd0;
            sh_q          <= 256'd0;
            rdata_d       <= 256'd0;
            rvalid_d      <= 1'b0;
            cmp_idx       <= 16'd0;
            frame_err     <= 1'b0;
            rd_err_cnt    <= 32'd0;
            rd_to_cnt     <= 32'd0;
            rd_to_tmr     <= 18'd0;
        end
        else begin
            case (st)
            //---------------- 写一帧 ----------------
            S_IDLE: begin
                // 只有 FDMA 完全空闲才起新帧，避免它还在忙时发请求
                if (enable && (!fifo_empty) && (!fdma_wbusy) && (!fdma_rbusy)) begin
                    cur_addr   <= FRAME_BASE +
                                  ((frame_wr_cnt & (N_FRAMES - 1)) * FRAME_BYTES);
                    wr_cnt     <= 16'd0;
                    frame_err  <= 1'b0;
                    fdma_wareq <= 1'b1;
                    st         <= S_WREQ;
                end
            end

            S_WREQ: begin
                if (fdma_wbusy) begin
                    fdma_wareq <= 1'b0;
                    st         <= S_WDATA;
                end
            end

            S_WDATA: begin
                if (pop) begin
                    if ((CHECK_SRC == 1) && (wr_cnt < VER_BEATS16))
                        shadow[wr_cnt[IDXW-1:0]] <= fifo_dout;   // 存影子
                    if (wr_cnt == (FRAME_BEATS16 - 16'd1))
                        st <= S_WDONE;
                    else
                        wr_cnt <= wr_cnt + 16'd1;
                end
            end

            S_WDONE: begin
                if (!fdma_wbusy) begin          // 补丁版 IP：B 响应全回来了
                    frame_wr_cnt <= frame_wr_cnt + 32'd1;
                    if (CHECK_SRC == 0) begin
                        st <= S_IDLE;           // 不校验，直接等下一帧
                    end
                    else begin
                        rd_idx     <= 16'd0;
                        rd_to_tmr  <= 18'd0;
                        fdma_rareq <= 1'b1;
                        st         <= S_RREQ;
                    end
                end
            end

            //---------------- 读回校验 ----------------
            S_RREQ: begin
                // FDMA 接管读请求（rbusy 拉高）才算开始；此处补超时：
                // 若 FDMA 一直不接管（曾导致采集长时间停帧），记一次超时后回 IDLE，
                // 宁可丢一帧校验也不允许状态机永久卡死。
                if (fdma_rbusy) begin
                    fdma_rareq <= 1'b0;
                    st         <= S_RDATA;
                end
                else if (rd_to_tmr >= RD_TIMEOUT) begin
                    rd_to_cnt      <= rd_to_cnt + 32'd1;
                    chk_bad_frames <= chk_bad_frames + 32'd1;
                    fdma_rareq     <= 1'b0;
                    st             <= S_IDLE;
                end
                else begin
                    rd_to_tmr <= rd_to_tmr + 18'd1;
                end
            end

            S_RDATA: begin
                // 影子 BRAM 寄存输出：地址用当前 rd_idx
                if ((CHECK_SRC == 1) && (rd_idx < VER_BEATS16))
                    sh_q <= shadow[rd_idx[IDXW-1:0]];
                else
                    sh_q <= 256'd0;

                if (r_beat) begin
                    rdata_d  <= fdma_rdata;     // 延后一拍，和 exp_word 对齐
                    pat_d    <= pat_word;       // 图案也必须同拍锁存（此时 rd_idx 还没 +1）
                    rvalid_d <= 1'b1;
                    cmp_idx  <= rd_idx;
                    rd_idx   <= rd_idx + 16'd1;
                end
                else begin
                    rvalid_d <= 1'b0;
                end

                if (cmp_bad) begin
                    frame_err <= 1'b1;
                    chk_err_beats <= chk_err_beats + 32'd1;
                    if (!frame_err) begin
                        first_err_idx <= cmp_idx;
                        first_err_exp <= exp_word;
                        first_err_got <= rdata_d;
                    end
                end

                //---- 超时计时（正常 ~15 us，这里给 200 us 宽松上限）----
                if (rd_to_tmr != RD_TIMEOUT)
                    rd_to_tmr <= rd_to_tmr + 18'd1;

                //---- 结束条件 ----
                // 以「FDMA 的 rbusy 落下」为准，不再要求精确数够 VER_BEATS。
                // 原写法 (rd_idx >= VER_BEATS16) 一旦少收到一拍就永远等下去，
                // 这是采集跑约 25 秒后必然停机的根因。
                if ((!fdma_rbusy) && (!rvalid_d)) begin
                    if (rd_idx != VER_BEATS16) begin
                        rd_err_cnt <= rd_err_cnt + 32'd1;   // 只记数，不停机
                        frame_err  <= 1'b1;
                    end
                    if (frame_err)
                        chk_bad_frames <= chk_bad_frames + 32'd1;
                    else
                        chk_ok_frames <= chk_ok_frames + 32'd1;
                    st <= S_IDLE;
                end
                else if (rd_to_tmr >= RD_TIMEOUT) begin
                    // FDMA 一直不结束：记一次超时，继续下一帧（rbusy 仍高时 S_IDLE 不会起新帧）
                    rd_to_cnt      <= rd_to_cnt + 32'd1;
                    frame_err      <= 1'b1;
                    chk_bad_frames <= chk_bad_frames + 32'd1;
                    st <= S_IDLE;
                end
            end

            default: st <= S_IDLE;
            endcase
        end
    end

endmodule
