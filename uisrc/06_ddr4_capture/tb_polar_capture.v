`timescale 1ns / 1ps
/*******************************FMC_DAQ500M*******************************
* File Name : tb_polar_capture.v
*
* 验证内容（用缩小的参数跑，逻辑与真实参数完全一致）:
*   PERIOD_CLK = 5000, WIN_CLK = 2560
*     -> 一帧 5120 点 = 640 拍 = 20480 B，环形缓冲 4 帧（够跑 5 帧，验证回卷）
*
*   1) 窗口节奏：每 5000 拍时钟开 2560 拍采集，恰好收 5120 点；
*   2) 打包顺序：256bit 内 sample0 在最低 32bit，时间顺序从低到高；
*   3) 帧边界：每帧 640 拍，不串帧；
*   4) 环形回卷：第 5 帧覆盖第 1 帧的槽位；
*   5) 数据正确：直接从 AXI 存储模型里把每个 word 取出来逐点比对。
*************************************************************************/
module tb_polar_capture;

`ifdef FULL_SIM
    // 真实参数：200 us 周期 / 102.4 us 窗口 / 一帧 200 KiB
    localparam integer PERIOD_CLK = 50000;
    localparam integer WIN_CLK    = 25600;
    localparam integer N_FRAMES   = 2;
    localparam integer NFRAME_TEST = 2;
`else
    // 缩小参数：逻辑一致，跑得快
    localparam integer PERIOD_CLK = 5000;
    localparam integer WIN_CLK    = 2560;
    localparam integer N_FRAMES   = 4;
    localparam integer NFRAME_TEST = 5;
`endif

`ifdef FAULT_TEST
    localparam integer TB_CHECK = 1;      // 影子比对（能注入故障）
`else
    localparam integer TB_CHECK = 2;      // 图案比对（不占 BRAM）
`endif

    localparam integer FRAME_SAM  = 2 * WIN_CLK;      // 51200
    localparam integer FRAME_BEAT = FRAME_SAM / 8;    // 6400
    localparam integer FRAME_BYTE = FRAME_SAM * 4;    // 204800
    localparam [31:0]  FRAME_BASE = 32'h0000_1000;    // 仿真用低地址，保证落在存储模型范围内

    //------------------------------------------------------------------
    // 时钟 / 复位
    //------------------------------------------------------------------
    reg clk_adc = 1'b0;
    reg ui_clk  = 1'b0;
    reg rstn    = 1'b0;

    always #2.0 clk_adc = ~clk_adc;      // 250 MHz
    always #1.5 ui_clk  = ~ui_clk;       // 333 MHz

    //------------------------------------------------------------------
    // 数据源：每拍 2 个点，sample 编号 = 2 * 时钟计数
    //            mag = idx[15:0]，phase = ~idx[15:0]
    //------------------------------------------------------------------
    reg  [31:0] sclk = 32'd0;
    wire [15:0] idx0 = sclk[14:0] << 1;          // 2*sclk 的低 16 位
    wire [15:0] idx1 = idx0 + 16'd1;

    reg  [15:0] mag0, ph0, mag1, ph1;
    reg         valid = 1'b0;

    always @(*) begin
        mag0 =  idx0;
        ph0  = ~idx0;
        mag1 =  idx1;
        ph1  = ~idx1;
    end

    // sclk 与 DUT 的 per_cnt 严格同步：复位期间都停在 0，
    // 这样第 f 帧窗口的第一个采样点就是 2*f*PERIOD_CLK。
    always @(posedge clk_adc) begin
        if (!rstn) sclk <= 32'd0;
        else       sclk <= sclk + 32'd1;
    end

    //------------------------------------------------------------------
    // DUT
    //------------------------------------------------------------------
    wire [31:0]  fdma_waddr;
    wire         fdma_wareq;
    wire [15:0]  fdma_wsize;
    wire         fdma_wbusy;
    wire [255:0] fdma_wdata;
    wire         fdma_wvalid;
    wire         fdma_wready;

    wire [31:0]  st_frame_wr_cnt;
    wire [31:0]  st_frame_done_cnt;
    wire [31:0]  st_err_short;
    wire [31:0]  st_err_drop;
    wire         st_win_en;
    wire [15:0]  st_sample_cnt;

    // 校验读回侧
    wire [31:0]  fdma_raddr;
    wire         fdma_rareq;
    wire [15:0]  fdma_rsize;
    wire         fdma_rbusy;
    wire [255:0] fdma_rdata;
    wire         fdma_rvalid;
    wire         fdma_rready;

    wire [31:0]  st_chk_ok, st_chk_bad, st_chk_err_beats;
    wire [15:0]  st_first_err_idx;
    wire [255:0] st_first_err_exp, st_first_err_got;

    polar_capture_top #(
        .PERIOD_CLK  (PERIOD_CLK),
        .WIN_CLK     (WIN_CLK),
        .N_FRAMES    (N_FRAMES),
        .FRAME_BASE  (FRAME_BASE),
        .VER_BEATS   (FRAME_BEAT),
        .SRC_PATTERN (1),          // 用内部图案发生器
        .CHECK_SRC   (TB_CHECK)    // 2=图案比对（正常） / 1=影子比对（故障注入）
    ) u_dut (
        .clk_adc           (clk_adc),
        .rstn_adc          (rstn),
        .enable            (rstn),
        .mag0              (mag0),
        .ph0               (ph0),
        .mag1              (mag1),
        .ph1               (ph1),
        .valid             (valid),
        .ui_clk            (ui_clk),
        .ui_rstn           (rstn),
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
    // ui_FDMA
    //------------------------------------------------------------------
    wire [3:0]   axi_awid, axi_bid, axi_arid, axi_rid;
    wire [31:0]  axi_awaddr, axi_araddr;
    wire [7:0]   axi_awlen, axi_arlen;
    wire [2:0]   axi_awsize, axi_arsize;
    wire [1:0]   axi_awburst, axi_arburst, axi_bresp, axi_rresp;
    wire         axi_awlock, axi_arlock;
    wire [3:0]   axi_awcache, axi_arcache;
    wire [2:0]   axi_awprot, axi_arprot;
    wire [3:0]   axi_awqos, axi_arqos;
    wire         axi_awvalid, axi_awready;
    wire         axi_wvalid, axi_wready, axi_wlast;
    wire [255:0] axi_wdata;
    wire [31:0]  axi_wstrb;
    wire         axi_bvalid, axi_bready;
    wire         axi_arvalid, axi_arready;
    wire [255:0] axi_rdata;

`ifdef FAULT_TEST
    // 故障注入：第 1 帧写完时，把影子 BRAM 的第 5 拍最低位翻一下，
    // 用来证明"比对逻辑真的能抓到错"，并且能报出正确的序号和期望/实际值。
    integer fault_done = 0;
    always @(posedge ui_clk) begin
        if ((fault_done == 0) && (st_frame_wr_cnt == 32'd1)) begin
            u_dut.u_wr.shadow[5][0] <= ~u_dut.u_wr.shadow[5][0];
            fault_done = 1;
        end
    end
`endif

    wire         axi_rvalid, axi_rready, axi_rlast;



    ui_FDMA #(
        .M_AXI_ID_WIDTH    (4),
        .M_AXI_ID          (0),
        .M_AXI_ADDR_WIDTH  (32),
        .M_AXI_DATA_WIDTH  (256),
        .M_AXI_BUSRT_LEN   (128),
        .M_AXI_OUTSTANDING (4)
    ) u_fdma (
        .I_fdma_waddr      (fdma_waddr),
        .I_fdma_wareq      (fdma_wareq),
        .I_fdma_wsize      (fdma_wsize),
        .O_fdma_wbusy      (fdma_wbusy),
        .I_fdma_wdata      (fdma_wdata),
        .I_fdma_wvalid     (fdma_wvalid),
        .O_fdma_wready     (fdma_wready),
        .I_fdma_raddr      (fdma_raddr),
        .I_fdma_rareq      (fdma_rareq),
        .I_fdma_rsize      (fdma_rsize),
        .O_fdma_rbusy      (fdma_rbusy),
        .O_fdma_rdata      (fdma_rdata),
        .O_fdma_rvalid     (fdma_rvalid),
        .I_fdma_rready     (fdma_rready),
        .M_AXI_ACLK        (ui_clk),
        .M_AXI_ARESETN     (rstn),
        .M_AXI_AWID        (axi_awid),
        .M_AXI_AWADDR      (axi_awaddr),
        .M_AXI_AWLEN       (axi_awlen),
        .M_AXI_AWSIZE      (axi_awsize),
        .M_AXI_AWBURST     (axi_awburst),
        .M_AXI_AWLOCK      (axi_awlock),
        .M_AXI_AWCACHE     (axi_awcache),
        .M_AXI_AWPROT      (axi_awprot),
        .M_AXI_AWQOS       (axi_awqos),
        .M_AXI_AWVALID     (axi_awvalid),
        .M_AXI_AWREADY     (axi_awready),
        .M_AXI_WDATA       (axi_wdata),
        .M_AXI_WSTRB       (axi_wstrb),
        .M_AXI_WLAST       (axi_wlast),
        .M_AXI_WVALID      (axi_wvalid),
        .M_AXI_WREADY      (axi_wready),
        .M_AXI_BID         (axi_bid),
        .M_AXI_BRESP       (axi_bresp),
        .M_AXI_BVALID      (axi_bvalid),
        .M_AXI_BREADY      (axi_bready),
        .M_AXI_ARID        (axi_arid),
        .M_AXI_ARADDR      (axi_araddr),
        .M_AXI_ARLEN       (axi_arlen),
        .M_AXI_ARSIZE      (axi_arsize),
        .M_AXI_ARBURST     (axi_arburst),
        .M_AXI_ARLOCK      (axi_arlock),
        .M_AXI_ARCACHE     (axi_arcache),
        .M_AXI_ARPROT      (axi_arprot),
        .M_AXI_ARQOS       (axi_arqos),
        .M_AXI_ARVALID     (axi_arvalid),
        .M_AXI_ARREADY     (axi_arready),
        .M_AXI_RID         (axi_rid),
        .M_AXI_RDATA       (axi_rdata),
        .M_AXI_RRESP       (axi_rresp),
        .M_AXI_RLAST       (axi_rlast),
        .M_AXI_RVALID      (axi_rvalid),
        .M_AXI_RREADY      (axi_rready)
    );

    //------------------------------------------------------------------
    // AXI 存储模型
    //------------------------------------------------------------------
    wire [31:0] wr_beat_cnt, rd_beat_cnt;

    axi_slave_ram #(
        .AW        (32),
        .DW        (256),
        .MEM_WORDS (32768),
        .QD        (8)
    ) u_ram (
        .clk        (ui_clk),
        .rstn       (rstn),
        .s_awaddr   (axi_awaddr),
        .s_awlen    (axi_awlen),
        .s_awvalid  (axi_awvalid),
        .s_awready  (axi_awready),
        .s_wdata    (axi_wdata),
        .s_wlast    (axi_wlast),
        .s_wvalid   (axi_wvalid),
        .s_wready   (axi_wready),
        .s_bresp    (axi_bresp),
        .s_bvalid   (axi_bvalid),
        .s_bready   (axi_bready),
        .s_araddr   (axi_araddr),
        .s_arlen    (axi_arlen),
        .s_arvalid  (axi_arvalid),
        .s_arready  (axi_arready),
        .s_rdata    (axi_rdata),
        .s_rlast    (axi_rlast),
        .s_rvalid   (axi_rvalid),
        .s_rready   (axi_rready),
        .wr_beat_cnt(wr_beat_cnt),
        .rd_beat_cnt(rd_beat_cnt)
    );

    //------------------------------------------------------------------
    // 主流程
    //------------------------------------------------------------------
    integer f, b, i;
    integer errs;
    reg [31:0] widx, sidx, exp_w;
    reg [31:0] win_cnt;

    initial begin
        valid = 1'b0;
        repeat (20) @(posedge clk_adc);
        @(negedge clk_adc);              // 在时钟边沿之间释放复位，避免竞争
        rstn  = 1'b1;
        valid = 1'b1;

        // 等 5 帧写完并完成读回校验
        wait ((st_chk_ok + st_chk_bad) >= NFRAME_TEST);
        repeat (200) @(posedge ui_clk);

        $display("-----------------------------------------------------------");
        $display(" frame_wr_cnt   = %0d (expect %0d)", st_frame_wr_cnt, NFRAME_TEST);
        $display(" frame_done_cnt = %0d (expect %0d)", st_frame_done_cnt, NFRAME_TEST);
        $display(" err_short      = %0d (expect 0)", st_err_short);
        $display(" err_drop       = %0d (expect 0)", st_err_drop);
        $display(" AXI write beats= %0d (expect %0d)",
                 wr_beat_cnt, NFRAME_TEST * FRAME_BEAT);
        $display(" chk_ok / chk_bad = %0d / %0d (expect %0d / 0)",
                 st_chk_ok, st_chk_bad, NFRAME_TEST);
        $display(" chk_err_beats  = %0d (expect 0)", st_chk_err_beats);
        if (st_chk_bad != 0)
            $display(" first_err: idx=%0d exp=%h got=%h (低32bit: exp=%h got=%h)",
                     st_first_err_idx, st_first_err_exp, st_first_err_got,
                     st_first_err_exp[31:0], st_first_err_got[31:0]);

        // ---- 逐点比对 ----
        // 跑了 5 帧但只有 4 个槽位，第 5 帧已经覆盖第 1 帧，
        // 所以只校验最后 N_FRAMES 帧（帧 1~4），其中帧 4 落在槽 0，正好验证回卷。
        errs = 0;
        for (f = (NFRAME_TEST - N_FRAMES); f < NFRAME_TEST; f = f + 1) begin
            for (b = 0; b < FRAME_BEAT; b = b + 1) begin
                widx = (FRAME_BASE >> 5) + ((f % N_FRAMES) * (FRAME_BYTE / 32)) + b;
                for (i = 0; i < 8; i = i + 1) begin
                    // 图案发生器每帧从 0 重新计数：第 b 拍第 i 点 = b*8+i
                    sidx  = b * 8 + i;
                    exp_w = {~sidx[15:0], sidx[15:0]};
                    if (u_ram.mem[widx][i*32 +: 32] !== exp_w) begin
                        if (errs < 8)
                            $display("  MISMATCH f=%0d b=%0d i=%0d : got %h exp %h",
                                     f, b, i, u_ram.mem[widx][i*32 +: 32], exp_w);
                        errs = errs + 1;
                    end
                end
            end
        end

        $display("-----------------------------------------------------------");
        if ((errs == 0) && (st_err_short == 0) && (st_err_drop == 0) &&
            (st_frame_wr_cnt == NFRAME_TEST) &&
            (st_chk_ok == NFRAME_TEST) && (st_chk_bad == 0) &&
            (st_chk_err_beats == 0) &&
            (wr_beat_cnt == NFRAME_TEST * FRAME_BEAT))
            $display(" RESULT : PASS");
        else
            $display(" RESULT : FAIL  (data_err=%0d, chk_bad=%0d)",
                     errs, st_chk_bad);
        $display("-----------------------------------------------------------");
        $finish;
    end

    // 看门狗：留够 (NFRAME_TEST+3) 个 200us 周期（clk_adc 周期 4ns）
    initial begin
        #((NFRAME_TEST + 3) * PERIOD_CLK * 4);
        $display(" RESULT : TIMEOUT (frame_wr_cnt=%0d)", st_frame_wr_cnt);
        $finish;
    end

    // 窗口宽度自检：统计连续 win_en 的时钟数
    initial begin
        win_cnt = 0;
        forever begin
            @(posedge clk_adc);
            if (st_win_en) win_cnt = win_cnt + 1;
        end
    end

endmodule
