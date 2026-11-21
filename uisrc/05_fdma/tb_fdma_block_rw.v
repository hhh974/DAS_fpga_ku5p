`timescale 1ns / 1ps
/*******************************FMC_DAQ500M*******************************
* File Name : tb_fdma_block_rw.v
* Description:
*   ui_FDMA + fdma_block_rw 的自检 testbench:
*     1) 写 1000 拍(32KB)到 BASE=0x1000, 数据为 {8{0xC0DE0000|计数}};
*     2) 读回 1000 拍, 逐拍逐 lane 比对;
*     3) 同时检查 AXI 侧: 每个 burst 不跨 4KB、WLAST 数量与 AW 数量一致。
*   地址 0x1000 + 1000*32 = 0x8A00, 会跨 4KB 边界, 专门用来验证 FDMA 的 4K 拆分。
*************************************************************************/
module tb_fdma_block_rw;

    localparam integer ADDR_W = 32;
    localparam integer DATA_W = 256;
    localparam integer BEATS  = 1000;
    localparam [31:0]  BASE   = 32'h0000_1000;

    reg clk  = 1'b0;
    reg rstn = 1'b0;
    always #1.5 clk = ~clk;                 // 333 MHz

    //---------------- 命令/数据流 ----------------
    reg                    wr_start = 1'b0;
    reg                    rd_start = 1'b0;
    reg  [ADDR_W-1:0]      wr_addr  = BASE;
    reg  [ADDR_W-1:0]      rd_addr  = BASE;
    reg  [15:0]            wr_beats = BEATS;
    reg  [15:0]            rd_beats = BEATS;
    wire                   wr_busy, wr_done, rd_busy, rd_done;

    reg  [DATA_W-1:0]      s_data;
    reg                    s_valid = 1'b0;
    wire                   s_ready;
    wire [DATA_W-1:0]      m_data;
    wire                   m_valid;
    reg                    m_ready = 1'b0;

    //---------------- FDMA 用户侧 ----------------
    wire [ADDR_W-1:0]      fdma_waddr, fdma_raddr;
    wire [15:0]            fdma_wsize, fdma_rsize;
    wire [DATA_W-1:0]      fdma_wdata, fdma_rdata;
    wire                   fdma_wbusy, fdma_wready, fdma_rbusy, fdma_rvalid, fdma_rready;
    wire                   fdma_wareq, fdma_wvalid, fdma_rareq;

    //---------------- AXI4 ----------------
    wire [3:0]             axi_awid, axi_bid, axi_arid, axi_rid;
    wire [ADDR_W-1:0]      axi_awaddr, axi_araddr;
    wire [7:0]             axi_awlen, axi_arlen;
    wire [2:0]             axi_awsize, axi_arsize;
    wire [1:0]             axi_awburst, axi_arburst, axi_bresp, axi_rresp;
    wire                   axi_awlock, axi_arlock;
    wire [3:0]             axi_awcache, axi_arcache;
    wire [2:0]             axi_awprot, axi_arprot;
    wire [3:0]             axi_awqos, axi_arqos;
    wire                   axi_awvalid, axi_awready;
    wire                   axi_wvalid, axi_wready, axi_wlast;
    wire [DATA_W-1:0]      axi_wdata;
    wire [DATA_W/8-1:0]    axi_wstrb;
    wire                   axi_bvalid, axi_bready;
    wire                   axi_arvalid, axi_arready;
    wire [DATA_W-1:0]      axi_rdata;
    wire                   axi_rvalid, axi_rready, axi_rlast;

    wire [31:0]            wr_beat_cnt, rd_beat_cnt;

    //==================================================================
    // DUT: ui_FDMA (5.1 + B 响应补丁)
    //==================================================================
    ui_FDMA #(
        .M_AXI_ID_WIDTH    (4),
        .M_AXI_ID          (0),
        .M_AXI_ADDR_WIDTH  (ADDR_W),
        .M_AXI_DATA_WIDTH  (DATA_W),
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
        .M_AXI_ACLK        (clk),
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

    //==================================================================
    // DUT: 驱动
    //==================================================================
    fdma_block_rw #(
        .AXI_ADDR_W (ADDR_W),
        .AXI_DATA_W (DATA_W),
        .RD_FIFO_AW (3)
    ) u_drv (
        .clk        (clk),
        .rstn       (rstn),
        .wr_start   (wr_start),
        .wr_addr    (wr_addr),
        .wr_beats   (wr_beats),
        .wr_busy    (wr_busy),
        .wr_done    (wr_done),
        .s_data     (s_data),
        .s_valid    (s_valid),
        .s_ready    (s_ready),
        .rd_start   (rd_start),
        .rd_addr    (rd_addr),
        .rd_beats   (rd_beats),
        .rd_busy    (rd_busy),
        .rd_done    (rd_done),
        .m_data     (m_data),
        .m_valid    (m_valid),
        .m_ready    (m_ready),
        .fdma_waddr (fdma_waddr),
        .fdma_wareq (fdma_wareq),
        .fdma_wsize (fdma_wsize),
        .fdma_wbusy (fdma_wbusy),
        .fdma_wdata (fdma_wdata),
        .fdma_wvalid(fdma_wvalid),
        .fdma_wready(fdma_wready),
        .fdma_raddr (fdma_raddr),
        .fdma_rareq (fdma_rareq),
        .fdma_rsize (fdma_rsize),
        .fdma_rbusy (fdma_rbusy),
        .fdma_rdata (fdma_rdata),
        .fdma_rvalid(fdma_rvalid),
        .fdma_rready(fdma_rready)
    );

    //==================================================================
    // 存储模型
    //==================================================================
    axi_slave_ram #(
        .AW        (ADDR_W),
        .DW        (DATA_W),
        .MEM_WORDS (32768),
        .QD        (8)
    ) u_ram (
        .clk        (clk),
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

    //==================================================================
    // 写数据源 / 读数据检查
    //==================================================================
    reg  [15:0] wcnt = 16'd0;
    wire [31:0] w_word = 32'hC0DE_0000 | {16'd0, wcnt};

    always @(*) s_data = {8{w_word}};

    always @(posedge clk) begin
        if (rstn && s_valid && s_ready)
            wcnt <= wcnt + 16'd1;
    end

    reg  [15:0] rcnt = 16'd0;
    reg         err  = 1'b0;
    reg  [31:0] err_cnt = 32'd0;
    wire [31:0] r_word = 32'hC0DE_0000 | {16'd0, rcnt};

    always @(posedge clk) begin
        if (rstn && m_valid && m_ready) begin
            if (m_data !== {8{r_word}}) begin
                err <= 1'b1;
                if (err_cnt < 4)
                    $display("[%0t] DATA MISMATCH @beat %0d : got %h exp %h",
                             $time, rcnt, m_data[31:0], r_word);
                err_cnt <= err_cnt + 1;
            end
            rcnt <= rcnt + 16'd1;
        end
    end

    //==================================================================
    // AXI 协议检查
    //==================================================================
    integer aw_bursts = 0, ar_bursts = 0, wlasts = 0, rlasts = 0;
    integer proto_err = 0;

    always @(posedge clk) begin
        if (rstn && axi_awvalid && axi_awready) begin
            aw_bursts = aw_bursts + 1;
            // 单次 burst 不能跨 4KB 边界
            if (((axi_awaddr[11:0]) + ((axi_awlen + 1) * 32)) > 4096) begin
                $display("[%0t] ERROR: AW burst crosses 4KB boundary (addr=%h len=%0d)",
                         $time, axi_awaddr, axi_awlen);
                proto_err = proto_err + 1;
            end
            // size 必须是 5 (=32B/beat)
            if (axi_awsize !== 3'd5) begin
                $display("[%0t] ERROR: AWSIZE=%0d (expect 5)", $time, axi_awsize);
                proto_err = proto_err + 1;
            end
        end
        if (rstn && axi_wvalid && axi_wready && axi_wlast)
            wlasts = wlasts + 1;
        if (rstn && axi_arvalid && axi_arready) begin
            ar_bursts = ar_bursts + 1;
            if (((axi_araddr[11:0]) + ((axi_arlen + 1) * 32)) > 4096) begin
                $display("[%0t] ERROR: AR burst crosses 4KB boundary (addr=%h len=%0d)",
                         $time, axi_araddr, axi_arlen);
                proto_err = proto_err + 1;
            end
        end
        if (rstn && axi_rvalid && axi_rready && axi_rlast)
            rlasts = rlasts + 1;
    end

    //==================================================================
    // 主流程
    //==================================================================
    initial begin
        rstn = 1'b0;
        repeat (10) @(posedge clk);
        rstn = 1'b1;
        repeat (20) @(posedge clk);

        $display("--------------------------------------------------");
        $display(" STEP 1 : write %0d beats to 0x%08h", BEATS, BASE);
        wr_addr  = BASE;
        wr_beats = BEATS;
        @(posedge clk);
        wr_start <= 1'b1;
        @(posedge clk);
        wr_start <= 1'b0;
        s_valid  <= 1'b1;
        wait (wr_done);
        @(posedge clk);
        s_valid <= 1'b0;
        $display(" write done: AXI write beats = %0d, AW bursts = %0d, WLAST = %0d",
                 wr_beat_cnt, aw_bursts, wlasts);

        $display(" STEP 2 : read  %0d beats from 0x%08h", BEATS, BASE);
        rd_addr  = BASE;
        rd_beats = BEATS;
        m_ready  <= 1'b1;
        @(posedge clk);
        rd_start <= 1'b1;
        @(posedge clk);
        rd_start <= 1'b0;
        wait (rd_done);
        wait (rcnt == BEATS);
        repeat (4) @(posedge clk);

        $display(" read  done: AXI read beats  = %0d, AR bursts = %0d, RLAST = %0d",
                 rd_beat_cnt, ar_bursts, rlasts);
        $display("--------------------------------------------------");
        if ((!err) && (proto_err == 0) &&
            (wr_beat_cnt == BEATS) && (rd_beat_cnt == BEATS) &&
            (wlasts == aw_bursts) && (rlasts == ar_bursts))
            $display(" RESULT : PASS");
        else
            $display(" RESULT : FAIL  (data_err=%0d, proto_err=%0d, wbeat=%0d/%0d, rbeat=%0d/%0d)",
                     err, proto_err, wr_beat_cnt, BEATS, rd_beat_cnt, BEATS);
        $display("--------------------------------------------------");
        $finish;
    end

    initial begin
        #200000;
        $display(" RESULT : TIMEOUT");
        $finish;
    end

endmodule
