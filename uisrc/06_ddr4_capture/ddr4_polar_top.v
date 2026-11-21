`timescale 1ns / 1ps
/*******************************FMC_DAQ500M*******************************
* File Name : ddr4_polar_top.v
* Description:
*   【上板自检顶层】把 ddr4_test 工程里的"图案读写测试"换成
*   "极坐标采集 -> 打包 -> FIFO -> FDMA -> DDR4 -> 读回图案比对"。
*
*   数据源用 polar_pat_gen（假极性数据），所以不需要 ADC，
*   片内 CHECK_SRC=2 直接把读回值和"按序号算出来的期望值"逐拍比对。
*
*   观测：
*     LED  常亮 = 校准完成 / 校验通过
*          快闪 = st_chk_bad != 0（DDR4 写读或打包出错）
*          慢闪 = DDR4 还没校准完
*     ILA  probe0[12:0] = {chk_bad_any, chk_err_any, win_en, err_short_any, err_drop_any,
*                          frame_wr_cnt[7:0]}
*          probe1[79:0] = {first_err_idx[15:0], first_err_exp[31:0], first_err_got[31:0]}
*          触发建议：chk_bad_any == 1（或 win_en 上升沿）
*
*   ⚠ 时钟：这个工程里 BD 只引出了 ui_clk(333.25 MHz)，所以采集逻辑也跑在 ui_clk 上
*     （真实系统里应该是 LMK 的 250 MHz，参数换成 PERIOD_CLK=50000/WIN_CLK=25600）。
*     因此本测试【不覆盖 250->333 MHz 异步跨时钟】，那部分要等和 ADC 工程合并后再验证。
*************************************************************************/
module ddr4_polar_top
(
    input  wire        sys_clk_p,
    input  wire        sys_clk_n,
    output wire        led,

    output wire [16:0] ddr4_rtl_0_adr,
    output wire [1:0]  ddr4_rtl_0_ba,
    output wire [0:0]  ddr4_rtl_0_bg,
    output wire [0:0]  ddr4_rtl_0_ck_c,
    output wire [0:0]  ddr4_rtl_0_ck_t,
    output wire [0:0]  ddr4_rtl_0_cke,
    output wire [0:0]  ddr4_rtl_0_cs_n,
    inout  wire [3:0]  ddr4_rtl_0_dm_n,
    inout  wire [31:0] ddr4_rtl_0_dq,
    inout  wire [3:0]  ddr4_rtl_0_dqs_c,
    inout  wire [3:0]  ddr4_rtl_0_dqs_t,
    output wire [0:0]  ddr4_rtl_0_odt,
    output wire        ddr4_rtl_0_reset_n,
    output wire        ddr4_rtl_0_act_n
);

    //------------------------------------------------------------------
    // 参数：ui_clk = 333.25 MHz
    //   200 µs   = 66650 拍
    //   102.4 µs = 34124 拍 -> 68248 点 -> 8531 拍 -> 272992 B
    //------------------------------------------------------------------
    localparam integer PERIOD_CLK = 66650;
    localparam integer WIN_CLK    = 34124;
    localparam integer FRAME_BEAT = (2 * WIN_CLK) / 8;      // 8531
    localparam integer N_FRAMES   = 1024;
    localparam [31:0]  FRAME_BASE = 32'h0100_0000;

    //------------------------------------------------------------------
    // BD
    //------------------------------------------------------------------
    wire        ui_clk;
    wire        ddr4_calib;                 // = init_calib_complete

    wire [31:0]  fdma_waddr, fdma_raddr;
    wire         fdma_wareq, fdma_rareq;
    wire [15:0]  fdma_wsize, fdma_rsize;
    wire         fdma_wbusy, fdma_rbusy;
    wire [255:0] fdma_wdata, fdma_rdata;
    wire         fdma_wvalid, fdma_rvalid, fdma_wready, fdma_rready;

    // 复位：以 calib 为异步复位源，同步释放
    reg [2:0] rst_sync;
    always @(posedge ui_clk or negedge ddr4_calib) begin
        if (!ddr4_calib) rst_sync <= 3'b000;
        else             rst_sync <= {rst_sync[1:0], 1'b1};
    end
    wire ui_rstn = rst_sync[2];

    //------------------------------------------------------------------
    // 采集 + 写 + 读回自检
    //------------------------------------------------------------------
    wire [31:0] st_frame_wr_cnt, st_frame_done_cnt;
    wire [31:0] st_err_short, st_err_drop;
    wire        st_win_en;
    wire [15:0] st_sample_cnt;
    wire [31:0] st_chk_ok, st_chk_bad, st_chk_err_beats;
    wire [15:0] st_first_err_idx;
    wire [255:0] st_first_err_exp, st_first_err_got;

    polar_capture_top #(
        .PERIOD_CLK  (PERIOD_CLK),
        .WIN_CLK     (WIN_CLK),
        .N_FRAMES    (N_FRAMES),
        .FRAME_BASE  (FRAME_BASE),
        .VER_BEATS   (FRAME_BEAT),      // 图案模式下整帧校验，不占 BRAM
        .SRC_PATTERN (1),               // 用内部假极性数据
        .CHECK_SRC   (2)                // 图案比对
    ) u_cap (
        .clk_adc           (ui_clk),
        .rstn_adc          (ui_rstn),
        .enable            (ui_rstn),

        .mag0              (16'd0),     // 图案模式，外部输入不用
        .ph0               (16'd0),
        .mag1              (16'd0),
        .ph1               (16'd0),
        .valid             (1'b0),

        .ui_clk            (ui_clk),
        .ui_rstn           (ui_rstn),

        .fdma_waddr        (fdma_waddr),
        .fdma_wareq        (fdma_wareq),
        .fdma_wsize        (fdma_wsize),
        .fdma_wbusy        (fdma_wbusy),
        .fdma_wdata        (fdma_wdata),
        .fdma_wvalid       (fdma_wvalid),
        .fdma_wready       (fdma_wready),

        .fdma_raddr        (fdma_raddr),
        .fdma_rareq        (fdma_rareq),
        .fdma_rsize        (fdma_rsize),
        .fdma_rbusy        (fdma_rbusy),
        .fdma_rdata        (fdma_rdata),
        .fdma_rvalid       (fdma_rvalid),
        .fdma_rready       (fdma_rready),

        .st_frame_wr_cnt   (st_frame_wr_cnt),
        .st_frame_done_cnt (st_frame_done_cnt),
        .st_err_short      (st_err_short),
        .st_err_drop       (st_err_drop),
        .st_win_en         (st_win_en),
        .st_sample_cnt     (st_sample_cnt),

        .st_chk_ok         (st_chk_ok),
        .st_chk_bad        (st_chk_bad),
        .st_chk_err_beats  (st_chk_err_beats),
        .st_first_err_idx  (st_first_err_idx),
        .st_first_err_exp  (st_first_err_exp),
        .st_first_err_got  (st_first_err_got)
    );

    //------------------------------------------------------------------
    // LED / ILA
    //------------------------------------------------------------------
    reg [27:0] blink_cnt;
    always @(posedge ui_clk) blink_cnt <= blink_cnt + 1'b1;

    wire chk_bad_any = (st_chk_bad != 32'd0) || (st_chk_err_beats != 32'd0);
    wire chk_err_any = (st_chk_err_beats != 32'd0);
    wire err_short_any = (st_err_short != 32'd0);
    wire err_drop_any  = (st_err_drop  != 32'd0);

    assign led = chk_bad_any   ? blink_cnt[25]      // 快闪：出错
               : (st_chk_ok != 0) ? 1'b1            // 常亮：校验通过
               : ddr4_calib     ? 1'b1              // 校准完成、测试进行中
                                : blink_cnt[27];    // 慢闪：未校准

    //------------------------------------------------------------------
    // ILA：位宽沿用工程里 ila_fdma 的 13 + 80，不需要重新生成 IP
    //   probe0 = 判决标志 + 窗口 + FDMA 握手 + 低 6 位帧号
    //   probe1 = 写入的 32bit 数据 / 读回的 32bit 数据 / 当前采集点数
    //
    // 看数据的方法：
    //   图案发生器让“第 k 个点”的 mag = k、phase = ~k，
    //   所以 probe1 低 32 位（wdata[31:0]）= {phase, magnitude} = {~k, k}；
    //   把 wdata 和 rdata 并排看，两列相同就是这一拍读写一致。
    //------------------------------------------------------------------
    ila_fdma u_ila (
        .clk    (ui_clk),
        .probe0 ({chk_bad_any, chk_err_any, st_win_en,
                  fdma_wvalid, fdma_wready,
                  fdma_rvalid, fdma_rready,
                  st_frame_wr_cnt[5:0]}),                       // 13 bit
        .probe1 ({fdma_wdata[31:0], fdma_rdata[31:0], st_sample_cnt[15:0]})  // 80 bit
    );

    //------------------------------------------------------------------
    // Block Design
    //------------------------------------------------------------------
    system_wrapper system_i (
        .sys_clk_clk_p          (sys_clk_p),
        .sys_clk_clk_n          (sys_clk_n),
        .sysrst_n               (1'b0),
        .ui_clk                 (ui_clk),
        .fdma_rstn              (ddr4_calib),

        .S_FDMA_0_i_fdma_waddr  (fdma_waddr),
        .S_FDMA_0_i_fdma_wareq  (fdma_wareq),
        .S_FDMA_0_i_fdma_wdata  (fdma_wdata),
        .S_FDMA_0_i_fdma_wsize  (fdma_wsize),
        .S_FDMA_0_i_fdma_wvalid (fdma_wvalid),
        .S_FDMA_0_o_fdma_wready (fdma_wready),
        .S_FDMA_0_o_fdma_wbusy  (fdma_wbusy),

        .S_FDMA_0_i_fdma_raddr  (fdma_raddr),
        .S_FDMA_0_i_fdma_rareq  (fdma_rareq),
        .S_FDMA_0_i_fdma_rsize  (fdma_rsize),
        .S_FDMA_0_i_fdma_rready (fdma_rready),
        .S_FDMA_0_o_fdma_rdata  (fdma_rdata),
        .S_FDMA_0_o_fdma_rvalid (fdma_rvalid),
        .S_FDMA_0_o_fdma_rbusy  (fdma_rbusy),

        .ddr4_rtl_0_adr         (ddr4_rtl_0_adr),
        .ddr4_rtl_0_ba          (ddr4_rtl_0_ba),
        .ddr4_rtl_0_bg          (ddr4_rtl_0_bg),
        .ddr4_rtl_0_ck_c        (ddr4_rtl_0_ck_c),
        .ddr4_rtl_0_ck_t        (ddr4_rtl_0_ck_t),
        .ddr4_rtl_0_cke         (ddr4_rtl_0_cke),
        .ddr4_rtl_0_cs_n        (ddr4_rtl_0_cs_n),
        .ddr4_rtl_0_dm_n        (ddr4_rtl_0_dm_n),
        .ddr4_rtl_0_dq          (ddr4_rtl_0_dq),
        .ddr4_rtl_0_dqs_c       (ddr4_rtl_0_dqs_c),
        .ddr4_rtl_0_dqs_t       (ddr4_rtl_0_dqs_t),
        .ddr4_rtl_0_odt         (ddr4_rtl_0_odt),
        .ddr4_rtl_0_reset_n     (ddr4_rtl_0_reset_n),
        .ddr4_rtl_0_act_n       (ddr4_rtl_0_act_n)
    );

endmodule
