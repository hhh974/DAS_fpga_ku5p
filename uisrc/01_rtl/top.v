/*******************************MILIANKE*******************************
*Company : MiLianKe Electronic Technology Co., Ltd.
*WebSite:https://www.milianke.com
*TechWeb:https://www.uisrc.com
*tmall-shop:https://milianke.tmall.com
*jd-shop:https://milianke.jd.com
*taobao-shop1: https://milianke.taobao.com
*Create Date: 2026/7/1
*Module Name:top
*File Name:top.v
*Description:FMC_DAQ500M_YXW9694_ADC
*The reference demo provided by Milianke is only used for learning.
*We cannot ensure that the demo itself is free of bugs, so users
*should be responsible for the technical problems and consequences
*caused by the use of their own products.
*Copyright: Copyright (c) MiLianKe
*All rights reserved.
*Revision: 1.0
*Signal description
*1) I_ input
*2) O_ output
*3) IO_ input output
*4) S_system internal signal
*5) n_ activ low
*6) dg_ debug signal
*7) r_ delay or register
*8) s_ state mechine
*********************************************************************/

/********************
--模块功能介绍
--1.版本号：FMC_DAQ500M_V1.0
--2.FMC_DAQ500M采集卡
*********************************************************************/

module top
(
    input                               sys_clk_p                  ,  //来自板卡时钟，（差分100mhz）
    input                               sys_clk_n                  ,

    input                               jesd_clk_p                 ,  //glbclk 用于core_clk,来自lmk 250mhz
    input                               jesd_clk_n                 ,
    input                               jesd_sysref_p              ,  //子类1同步 脉冲模式 来自lmk 7.8125mhz
    input                               jesd_sysref_n              ,
    input                               GTH_REFCLK_P               ,  //refclk 用于物理层的GT 来自lmk 250mhz
    input                               GTH_REFCLK_N               ,
    input                [   3: 0]      GTH_RXP                    ,  //4lane  serdes速率10ghz
    input                [   3: 0]      GTH_RXN                    ,

    output                              LMK04828_SPI_CS            , // lmk配置
    output                              LMK04828_SPI_RESET         ,
    output                              LMK04828_SPI_CLK           ,
    output                              LMK04828_SPI_SDIO          ,
    output                              LMK04828_SYNC              ,
    input                               LMK04828_LD1               , //lmk pll 锁定指示
    input                               LMK04828_LD2               , //lmk pll 锁定指示

    output                              AD9694_SYNC1_P             , //yxw9694两个链路的sync
//    output                              AD9694_SYNC1_N             ,
    output                              AD9694_SYNC2_P             ,
//    output                              AD9694_SYNC2_N             ,
                       
    output                              AD9694_SPI_SCLK            , //yxw9694配置
    output                              AD9694_SPI_CS              ,
    output                              AD9694_SPI_SDIO            ,
    output                              AD9694_SPI_PDWN            ,

    input                               sync_fpga                  , // J8外部同步脉冲输入，AC13/Bank84

    // PCIe Gen3 x8，lane 下标与板卡连接器编号一致。
    input  wire [7:0]                   pcie_rxp                   ,
    input  wire [7:0]                   pcie_rxn                   ,
    output wire [7:0]                   pcie_txp                   ,
    output wire [7:0]                   pcie_txn                   ,
    input  wire                         pcie_refclk_p              ,
    input  wire                         pcie_refclk_n              ,
    input  wire                         pcie_perst_n               ,

    //---------------- DDR4 (MIG) 物理接口 ----------------
    output wire [16:0]                  ddr4_rtl_0_adr             ,
    output wire [1:0]                   ddr4_rtl_0_ba              ,
    output wire [0:0]                   ddr4_rtl_0_bg              ,
    output wire [0:0]                   ddr4_rtl_0_ck_c            ,
    output wire [0:0]                   ddr4_rtl_0_ck_t            ,
    output wire [0:0]                   ddr4_rtl_0_cke             ,
    output wire [0:0]                   ddr4_rtl_0_cs_n            ,
    inout  wire [3:0]                   ddr4_rtl_0_dm_n            ,
    inout  wire [31:0]                  ddr4_rtl_0_dq              ,
    inout  wire [3:0]                   ddr4_rtl_0_dqs_c           ,
    inout  wire [3:0]                   ddr4_rtl_0_dqs_t           ,
    output wire [0:0]                   ddr4_rtl_0_odt             ,
    output wire                         ddr4_rtl_0_reset_n         ,
    output wire                         ddr4_rtl_0_act_n           ,

    //---------------- 主板 PCIe 状态灯，开漏释放后由板上拉高点亮 ----------------
    output wire                         led_pcie_link              , // LED1 / D3 / AC16：链路建立
    output wire                         led_pcie_reset_released      // LED2 / D5 / AE18：PERST# 已释放
);

/*******************************************时钟管理**************************************************/
    wire                                clk_100m                    ;
    wire                                clk_100m_ibuf               ;
    wire                                clk_100m_buf                ;
    wire                                pll_locked                  ;

    // 100 MHz 差分时钟只保留【一个】IBUFDS：
    //   一路经 BUFG 直接给 MIG（MIG 不允许级联 MMCM，必须是不经 MMCM 的时钟）
    //   一路给 clk_wiz 的 Global_buffer 输入，产生 ADC 逻辑用的 clk_100m
    IBUFDS #(
        .DIFF_TERM      ("FALSE"),
        .IOSTANDARD     ("DIFF_SSTL135")
    ) u_sysclk_ibufds (
        .I                              (sys_clk_p                  ),
        .IB                             (sys_clk_n                  ),
        .O                              (clk_100m_ibuf              )
    );

    BUFG u_sysclk_bufg (
        .I                              (clk_100m_ibuf              ),
        .O                              (clk_100m_buf               )
    );

    // Bank 65 的 DCI 先完成启动校准，再允许 MIG 开始 DDR4 训练。
    wire                                ddr_sys_reset              ;
    ddr_dci_startup u_ddr_dci_startup (
        .clk_ref                        (clk_100m_buf               ),
        .mig_reset                      (ddr_sys_reset             )
    );

	clk_wiz_0 clk_0(
		.clk_100m                           (clk_100m                  ),// output clk_100m
		.locked                             (pll_locked                ),// output locked

		.clk_in1                            (clk_100m_buf              ) // input clk_in1 (Global_buffer)
	);

/****************************************************************************************************/

	//先配置LMK04828时钟芯片，然后配置YXW9694芯片，接着配置、复位jesd204b链路，最后控制LMK04828芯片发送sysref脉冲完成子类1同步。

/*******************************************LMK04828配置**********************************************/
    wire                                LMK04828_SPI_config_OK     ;
    wire                                LMK04828_puls_mode         ;
	
	assign LMK04828_SYNC = 'b0;  //本方案使用LMK的寄存器写入控制触发脉冲，该引脚未使用，置0。

	ui_lmk04828_config  ui_lmk04828_config (
		.I_sys_clk                          (clk_100m                  ),
		.I_rst_n                            (pll_locked                ),
		.O_spi_clk                          (LMK04828_SPI_CLK          ),
		.O_spi_mosi                         (LMK04828_SPI_SDIO         ),
		.O_spi_cs                           (LMK04828_SPI_CS           ),
		.I_pulse                            (LMK04828_puls_mode        ),
		.O_lmk04828_rst                     (LMK04828_SPI_RESET        ),
		.O_config_ok                        (LMK04828_SPI_config_OK    ) 
	);
	
/****************************************************************************************************/

/*******************************************YXW9694配置**********************************************/
    wire                                O_spi_clk                  ;
    wire                                O_spi_cs                   ;
    wire                                O_spi_mosi                 ;
    wire                                O_config_ok                ;
    wire                                AD9694_SPI_config_OK       ;

	assign AD9694_SPI_PDWN = 'b0;  //掉电输入/待机（高电平有效）

	ui_ad9694_config ui_ad9694_config(
		.I_sys_clk                          (clk_100m                  ),// (input)
		.I_rst_n                            (LMK04828_SPI_config_OK    ),// (input)
		.O_spi_clk                          (AD9694_SPI_SCLK           ),// (output)
		.O_spi_cs                           (AD9694_SPI_CS             ),// (output)
		.O_spi_mosi                         (AD9694_SPI_SDIO           ),// (output)
		.O_config_ok                        (AD9694_SPI_config_OK      ),// (output)
		.O_AD9694_rst                       (                          ) // (output)
	);
/****************************************************************************************************/


/*****************************************JESD204B AXI配置*******************************************/
    wire                                jesd_rx_reset               ;
    wire                                jesd_config_start           ;

	//将配置jesd204b的相关读写转换为AXI总线模式，送入jesd204b ip
	//AXI读写相关信号
    wire               [  11: 0]        s_axi_awaddr                ;
    wire                                s_axi_awvalid               ;
    wire                                s_axi_awready               ;
    wire               [  31: 0]        s_axi_wdata                 ;
    wire               [   3: 0]        s_axi_wstrb                 ;
    wire                                s_axi_wvalid                ;
    wire                                s_axi_wready                ;
    wire               [   1: 0]        s_axi_bresp                 ;
    wire                                s_axi_bvalid                ;
    wire                                s_axi_bready                ;
    wire               [  11: 0]        s_axi_araddr                ;
    wire                                s_axi_arvalid               ;
    wire                                s_axi_arready               ;
    wire               [  31: 0]        s_axi_rdata                 ;
    wire               [   1: 0]        s_axi_rresp                 ;
    wire                                s_axi_rvalid                ;
    wire                                s_axi_rready                ;

    wire               [  31: 0]        config_wr_data              ;
    wire               [  11: 0]        config_wr_addr              ;
    wire                                config_wr_start             ;
    wire                                config_wr_finish            ;
    wire                                config_rd_start             ;
    wire               [  11: 0]        config_rd_addr              ;
    wire                                config_rd_finish            ;
    wire               [  31: 0]        config_rd_data              ;

	config_write config_write_inst(
		.reset                              (!pll_locked               ),
		.clk                                (clk_100m                  ),
		.config_start                       (jesd_config_start         ),
		.config_wr_data                     (config_wr_data            ),
		.config_wr_addr                     (config_wr_addr            ),
		.config_wr_start                    (config_wr_start           ),
		.config_wr_finish                   (config_wr_finish          ) 
	);

    axi_read_write axi_read_write_inst(
		.reset                              (!pll_locked               ),
		.clk                                (clk_100m                  ),
		.config_wr_data                     (config_wr_data            ),
		.config_wr_addr                     (config_wr_addr            ),
		.config_wr_start                    (config_wr_start           ),
		.config_wr_finish                   (config_wr_finish          ),
		.config_data_out                    (config_rd_data            ),
		.config_rd_addr                     (config_rd_addr            ),
		.config_rd_start                    (config_rd_start           ),
		.config_rd_finish                   (config_rd_finish          ),
		// axi bus signals    
		.s_axi_aresetn                      (s_axi_aresetn             ),
		.s_axi_awaddr                       (s_axi_awaddr              ),
		.s_axi_awvalid                      (s_axi_awvalid             ),
		.s_axi_awready                      (s_axi_awready             ),
		.s_axi_wdata                        (s_axi_wdata               ),
		.s_axi_wstrb                        (s_axi_wstrb               ),
		.s_axi_wvalid                       (s_axi_wvalid              ),
		.s_axi_wready                       (s_axi_wready              ),
		.s_axi_bresp                        (s_axi_bresp               ),
		.s_axi_bvalid                       (s_axi_bvalid              ),
		.s_axi_bready                       (s_axi_bready              ),
		.s_axi_araddr                       (s_axi_araddr              ),
		.s_axi_arvalid                      (s_axi_arvalid             ),
		.s_axi_arready                      (s_axi_arready             ),
		.s_axi_rdata                        (s_axi_rdata               ),
		.s_axi_rresp                        (s_axi_rresp               ),
		.s_axi_rvalid                       (s_axi_rvalid              ),
		.s_axi_rready                       (s_axi_rready              ) 
    );

/****************************************************************************************************/

/*****************************************生成相关配置信号********************************************/
	// 上电时序：等 AD9694 配置完成 -> 复位 JESD -> 启动 JESD 配置 -> 发 sysref 脉冲
	// 具体节拍见 jesd_bringup_seq.v 文件头注释
	wire               [   7: 0]        bringup_state               ;

	jesd_bringup_seq jesd_bringup_seq_inst(
		.I_sys_clk                          (clk_100m                  ),
		.I_cfg_ok                           (AD9694_SPI_config_OK      ),
		.O_jesd_rx_reset                    (jesd_rx_reset             ),
		.O_jesd_config_start                (jesd_config_start         ),
		.O_lmk_pulse                        (LMK04828_puls_mode        ),
		.O_state                            (bringup_state             )
	);
/****************************************************************************************************/

/********************************jesd204b clock management********************************************/
    wire                                glblclk                     ;
    wire                                refclk                      ;
    wire                                sysref                      ;
	ui_jesd204b_clock_management  ui_jesd204b_clock_management_inst (
		.jesd_clk_p                         (jesd_clk_p                ),
		.jesd_clk_n                         (jesd_clk_n                ),
		.GTH_REFCLK_P                       (GTH_REFCLK_P              ),
		.GTH_REFCLK_N                       (GTH_REFCLK_N              ),
		.jesd_sysref_p                      (jesd_sysref_p             ),
		.jesd_sysref_n                      (jesd_sysref_n             ),
		.glblclk                            (glblclk                   ),
		.refclk                             (refclk                    ),
		.sysref                             (sysref                    ) 
	);

/****************************************************************************************************/

/**************************************jesd204b interface********************************************/
    wire                                rx_sync                     ;
    wire                                rx_aclk                     ;
    wire                                rx_aresetn                  ;
    wire                                rx_tvalid                   ;
    wire               [   3: 0]        rx_start_of_frame           ;
    wire               [   3: 0]        rx_end_of_frame             ;
    wire               [  15: 0]        rx_frame_error              ;
    wire                                gtx_reset_vio               ;
    wire               [ 127: 0]        rx_tdata                    ;
    wire                                rx_sys_reset                ;
    JESD204B_interface_Mod jesd204b_interface_inst(
		.refclk                             (refclk                    ),
		.rx_core_clk                        (glblclk                   ),
		.drpclk                             (clk_100m                  ),
		// Rx
		.rx_reset                           (jesd_rx_reset             ),
		.rx_sysref                          (sysref                    ),
		.rx_sync                            (rx_sync                   ),
		.rxp                                (GTH_RXP                   ),
		.rxn                                (GTH_RXN                   ),
		// Rx AXI-S interface for each lane
		.rx_aresetn                         (                          ),
		.rx_start_of_frame                  (rx_start_of_frame         ),
		.rx_end_of_frame                    (rx_end_of_frame           ),
		.rx_frame_error                     (rx_frame_error            ),
		.rx_tdata                           (rx_tdata                  ),
		.rx_tvalid                          (rx_tvalid                 ),
		// AXI-Lite Control/Status
		.s_axi_aclk                         (clk_100m                  ),
		.s_axi_aresetn                      (s_axi_aresetn             ),
		.s_axi_awaddr                       (s_axi_awaddr              ),
		.s_axi_awvalid                      (s_axi_awvalid             ),
		.s_axi_awready                      (s_axi_awready             ),
		.s_axi_wdata                        (s_axi_wdata               ),
		.s_axi_wstrb                        (s_axi_wstrb               ),
		.s_axi_wvalid                       (s_axi_wvalid              ),
		.s_axi_wready                       (s_axi_wready              ),
		.s_axi_bresp                        (s_axi_bresp               ),
		.s_axi_bvalid                       (s_axi_bvalid              ),
		.s_axi_bready                       (s_axi_bready              ),
		.s_axi_araddr                       (s_axi_araddr              ),
		.s_axi_arvalid                      (s_axi_arvalid             ),
		.s_axi_arready                      (s_axi_arready             ),
		.s_axi_rdata                        (s_axi_rdata               ),
		.s_axi_rresp                        (s_axi_rresp               ),
		.s_axi_rvalid                       (s_axi_rvalid              ),
		.s_axi_rready                       (s_axi_rready              ) 
    );
	
	assign AD9694_SYNC1_P = rx_sync;
	assign AD9694_SYNC2_P = rx_sync;

/****************************************************************************************************/

/**************************************jesd204b 接收数据拆分********************************************/
	// 2 条 link x 64bit -> 4 通道 x 2 相 x 14bit；rx_tdata 到 *_sample 共 2 拍延迟
	wire               [  13: 0]        cha_sample0                 ;
	wire               [  13: 0]        cha_sample1                 ;
	wire               [  13: 0]        chb_sample0                 ;
	wire               [  13: 0]        chb_sample1                 ;
	wire               [  13: 0]        chc_sample0                 ;
	wire               [  13: 0]        chc_sample1                 ;
	wire               [  13: 0]        chd_sample0                 ;
	wire               [  13: 0]        chd_sample1                 ;
	wire                                adc_data_valid              ;

    wire [15:0] adc_sample_error;
	jesd_rx_unpack jesd_rx_unpack_inst(
        .I_frame_error  (rx_frame_error),
        .O_sample_error (adc_sample_error),
		.I_clk                              (glblclk                   ),
		.I_rx_tdata                         (rx_tdata                  ),
		.I_rx_tvalid                        (rx_tvalid                 ),
		.O_data_valid                       (adc_data_valid            ),
		.O_cha_s0                           (cha_sample0               ),
		.O_cha_s1                           (cha_sample1               ),
		.O_chb_s0                           (chb_sample0               ),
		.O_chb_s1                           (chb_sample1               ),
		.O_chc_s0                           (chc_sample0               ),
		.O_chc_s1                           (chc_sample1               ),
		.O_chd_s0                           (chd_sample0               ),
		.O_chd_s1                           (chd_sample1               )
	);

	wire signed [15:0] cha_i0;
	wire signed [15:0] cha_i1;
	wire signed [15:0] cha_q0;
	wire signed [15:0] cha_q1;
	wire signed [15:0] cha_magnitude0;
	wire signed [15:0] cha_phase0;
	wire signed [15:0] cha_magnitude1;
	wire signed [15:0] cha_phase1;
	wire               cha_iq_valid;
	wire               cha_polar_valid;
	(* MARK_DEBUG = "TRUE" *) wire cha_overflow;

	IQ_demodulation iq_demodulation_inst (
		.I_clk                              (glblclk                   ),
		.I_aresetn                          (pll_locked                ),
		.I_data_valid                       (adc_data_valid            ),
		.I_sample0                          (cha_sample0               ),
		.I_sample1                          (cha_sample1               ),
		.O_i0                               (cha_i0                    ),
		.O_i1                               (cha_i1                    ),
		.O_q0                               (cha_q0                    ),
		.O_q1                               (cha_q1                    ),
		.O_data_valid                       (cha_iq_valid              ),
		.O_magnitude0                       (cha_magnitude0            ),
		.O_phase0                           (cha_phase0                ),
		.O_magnitude1                       (cha_magnitude1            ),
		.O_phase1                           (cha_phase1                ),
		.O_polar_valid                      (cha_polar_valid           ),
		.O_overflow                         (cha_overflow              )
	);
	
	// 注意：这颗 ILA 与 DDR4 的 ila_fdma 挂在不同时钟域（glblclk vs ui_clk），
	// 两个 dbg_hub 的跨时钟约束会让 opt_design 挂掉，所以默认屏蔽。
	// 需要恢复 ADC 的 ILA 时，在工程里加宏 WITH_ADC_ILA（或把这两行注释去掉）。
`ifdef WITH_ADC_ILA
	ila_data ila_data (
		.clk                                (glblclk                   ),// input wire clk
		.probe0                             (cha_sample0               ),// input wire [15:0]  probe0  
		.probe1                             (cha_sample1               ),// input wire [15:0]  probe1 
		.probe2                             (chb_sample0               ),// input wire [15:0]  probe2 
		.probe3                             (chb_sample1               ),// input wire [15:0]  probe3 
		.probe4                             (chc_sample0               ),// input wire [15:0]  probe4 
		.probe5                             (chc_sample1               ),// input wire [15:0]  probe5 
		.probe6                             (chd_sample0               ),// input wire [15:0]  probe6 
		.probe7                             (chd_sample1               ),// input wire [15:0]  probe7
		.probe8                             (cha_i0                    ),
		.probe9                             (cha_i1                    ),
		.probe10                            (cha_q0                    ),
		.probe11                            (cha_q1                    ),
		.probe12                            (cha_iq_valid              ),
		.probe13                            (cha_magnitude0            ),
		.probe14                            (cha_phase0                ),
		.probe15                            (cha_magnitude1            ),
		.probe16                            (cha_phase1                ),
		.probe17                            (cha_polar_valid           )
	); 
`endif
 
/****************************************************************************************************/
    //---------------- FDMA write-only capture ----------------
    wire [31:0]  fdma_waddr;
    wire         fdma_wareq;
    wire [15:0]  fdma_wsize;
    wire         fdma_wbusy;
    wire [255:0] fdma_wdata;
    wire         fdma_wvalid;
    wire         fdma_wready;
    wire         fdma_werror;
    wire         data_werror, meta_werror;
    wire         st_write_error;
    wire [9:0]   fifo_highwater_ui;
    reg          write_error_latched = 1'b0;
    wire         write_error_ui = write_error_latched || fdma_werror;

    wire ui_clk;
    wire ddr4_calib;

    (* ASYNC_REG = "TRUE" *) reg [2:0] ui_rst_sync = 3'b000;
    always @(posedge ui_clk or negedge ddr4_calib)
        if (!ddr4_calib) ui_rst_sync <= 3'b000;
        else             ui_rst_sync <= {ui_rst_sync[1:0], 1'b1};
    wire ui_rstn = ui_rst_sync[2];
    // 独立于会话clear保留B错误；只有基础UI复位才能恢复。
    always @(posedge ui_clk) begin
        if (!ui_rstn) write_error_latched <= 1'b0;
        else if (fdma_werror) write_error_latched <= 1'b1;
    end

    (* ASYNC_REG = "TRUE" *) reg [2:0] cap_rst_sync = 3'b000;
    always @(posedge glblclk or negedge pll_locked)
        if (!pll_locked) cap_rst_sync <= 3'b000;
        else             cap_rst_sync <= {cap_rst_sync[1:0], 1'b1};

    (* ASYNC_REG = "TRUE" *) reg [1:0] calib_sync_adc = 2'b00;
    always @(posedge glblclk)
        calib_sync_adc <= {calib_sync_adc[0], ddr4_calib};
    wire pcie_axi_clk;
    wire pcie_axi_rstn;
    wire capture_start_pcie;
    wire capture_stop_pcie;
    reg [15:0] command_sequence_pcie = 0;
    wire [15:0] command_sequence_ui;
    always @(posedge pcie_axi_clk) begin
        if (!pcie_axi_rstn)
            command_sequence_pcie <= 0;
        else if (capture_start_pcie || capture_stop_pcie)
            command_sequence_pcie <= command_sequence_pcie + 1'b1;
    end
    xpm_cdc_gray #(
        .WIDTH(16), .DEST_SYNC_FF(2), .REG_OUTPUT(1), .INIT_SYNC_FF(1)
    ) u_command_sequence_cdc (
        .src_clk(pcie_axi_clk), .src_in_bin(command_sequence_pcie),
        .dest_clk(ui_clk), .dest_out_bin(command_sequence_ui)
    );
    wire          session_request;
    wire [231:0]  session_payload;
    wire [895:0]  session_response;
    wire          session_busy;
    wire          session_valid;
    wire          session_pause_ui;
    wire          session_clear_ui;
    wire          session_clear_host;
    wire          session_clear_adc;
    wire          session_stopped;
    wire          session_cursor_idle;
    wire          session_mailbox_idle;
    wire [63:0]   session_produced;
    wire [63:0]   session_consumed;
    wire [31:0]   session_flags;
    wire [31:0]   session_delay;
    wire          capture_ui_rstn = ui_rstn && !session_clear_ui;
    wire          capture_host_rstn = pcie_axi_rstn && !session_clear_host;
    wire          capture_adc_rstn;
    // INIT 清理先在 ADC 域寄存；基础复位仍能在停钟时断言，FIFO 复位源端不经过组合合并。
    capture_adc_reset u_capture_adc_reset (
        .clk_adc           (glblclk           ),
        .base_rstn_adc     (cap_rst_sync[2]   ),
        .clear_adc         (session_clear_adc ),
        .capture_rstn_adc  (capture_adc_rstn  )
    );
    wire ring_ready_ui;
    wire ack_error, mailbox_read_timeout, mailbox_write_timeout;
    wire [31:0] consumed_blocks_ui;
    wire [31:0] st_frame_wr_cnt;
    wire st_fifo_overflow, st_sample_gap, st_capture_active, st_write_timeout, st_ring_full;
    wire capture_idle_ui;
    wire [1:0] st_writer_state;
    wire [15:0] clk_ratio;
    wire [31:0] window_samples_pcie, trigger_delay_pcie, capture_status_pcie;
    wire capture_raw_adc_pcie;
    wire [31:0] capture_data_mode_pcie, window_mode_ui;
    wire [1:0] window_mode_adc;
    wire window_raw_adc_ui, window_raw_adc_adc;
    wire capture_busy_pcie, capture_ready_pcie, capture_empty_pcie;
    wire window_enable_adc, window_apply_ui, window_armed_ui, window_overrun_ui;
    wire window_config_error_ui, window_config_busy_ui;
    wire [31:0] window_samples_ui, window_slot_bytes_ui, window_slot_count_ui;
    wire [31:0] window_first_addr_ui, window_last_addr_ui;
    wire [31:0] window_samples_adc, window_delay_adc, window_slot_count_adc;

    // START先锁定窗口参数，完整跨域并配置DDR几何之后才接受J8上升沿。
    capture_window_config #(.EXTENDED_CONFIG(1)) u_capture_config (
        .cfg_mode_host(capture_data_mode_pcie),
        .produced_total_ui(session_produced), .consumed_total_ui(session_consumed),
        .mode_ui(window_mode_ui), .mode_adc(window_mode_adc),
        .host_clk(pcie_axi_clk), .host_rstn(capture_host_rstn),
        .start_command(capture_start_pcie), .stop_command(capture_stop_pcie),
        .cfg_samples_host(window_samples_pcie), .cfg_delay_host(trigger_delay_pcie),
        .cfg_raw_adc_host(capture_raw_adc_pcie),
        .session_stopped(session_stopped), .session_delay(session_delay),
        .busy_host(capture_busy_pcie), .ready_host(capture_ready_pcie),
        .empty_host(capture_empty_pcie), .status_host(capture_status_pcie),
        .ui_clk(ui_clk), .ui_rstn(capture_ui_rstn), .ready_ui(ring_ready_ui), .idle_ui(capture_idle_ui),
        .produced_ui(st_frame_wr_cnt), .consumed_ui(consumed_blocks_ui),
        .fault_status_ui({write_error_ui, mailbox_write_timeout, mailbox_read_timeout, ack_error,
                          st_ring_full, st_write_timeout, st_sample_gap, st_fifo_overflow}),
        .armed_ui(window_armed_ui), .overrun_ui(window_overrun_ui),
        .cfg_apply_ui(window_apply_ui), .samples_ui(window_samples_ui),
        .slot_bytes_ui(window_slot_bytes_ui), .slot_count_ui(window_slot_count_ui),
        .first_addr_ui(window_first_addr_ui), .last_addr_ui(window_last_addr_ui),
        .config_error_ui(window_config_error_ui), .config_busy_ui(window_config_busy_ui),
        .clk_adc(glblclk), .enable_adc(window_enable_adc),
        .samples_adc(window_samples_adc), .delay_adc(window_delay_adc), .slot_count_adc(window_slot_count_adc),
        .raw_adc_ui(window_raw_adc_ui), .raw_adc_adc(window_raw_adc_adc)
    );
    wire cap_enable = cap_rst_sync[2] && calib_sync_adc[1] && window_enable_adc;

    wire [31:0] data_waddr;
    wire [15:0] data_wsize;
    wire data_wareq, data_wvalid, data_wbusy, data_wready;
    wire [255:0] data_wdata;

    // 首1MiB保留邮箱；其余DDR按实际窗口长度紧密排布，每个同步脉冲对应一帧。
    window_capture_writer #(
        .FRAME_BEATS(157), .SLOT_BYTES(5024),
        .N_FRAMES(427236), .FRAME_BASE(32'h00100000)
    ) u_ddr4_cap (
        .clk_adc(glblclk), .rstn_adc(capture_adc_rstn), .enable(cap_enable),
        .sync_fpga(sync_fpga), .cfg_samples_adc(window_samples_adc),
        .cfg_delay_adc(window_delay_adc), .cfg_slot_count_adc(window_slot_count_adc),
        .cfg_apply_ui(window_apply_ui), .cfg_samples_ui(window_samples_ui),
        .cfg_slot_bytes_ui(window_slot_bytes_ui), .cfg_first_addr_ui(window_first_addr_ui),
        .cfg_last_addr_ui(window_last_addr_ui),
        .valid(cha_polar_valid), .mag0(cha_magnitude0), .ph0(cha_phase0),
        .mag1(cha_magnitude1), .ph1(cha_phase1),
        .cfg_raw_adc_adc(window_raw_adc_adc), .raw_adc_valid(adc_data_valid),
        .raw_adc_sample0(cha_sample0), .raw_adc_sample1(cha_sample1),
        .cfg_raw_xy_adc(window_mode_adc == 2),
        .raw_adc_y_sample0(chb_sample0), .raw_adc_y_sample1(chb_sample1),
        .raw_adc_error(adc_sample_error[7:0]),
        .fdma_werror(data_werror || write_error_ui), .st_write_error(st_write_error),
        .st_fifo_highwater(fifo_highwater_ui),
        .ui_clk(ui_clk), .ui_rstn(capture_ui_rstn),
        .session_pause(session_pause_ui), .cursor_idle(session_cursor_idle),
        .produced_total(session_produced),
        .consumed_blocks_ui(consumed_blocks_ui),
        .fdma_waddr(data_waddr), .fdma_wsize(data_wsize),
        .fdma_wareq(data_wareq), .fdma_wdata(data_wdata),
        .fdma_wvalid(data_wvalid), .fdma_wbusy(data_wbusy), .fdma_wready(data_wready),
        .st_frame_wr_cnt(st_frame_wr_cnt), .st_fifo_overflow(st_fifo_overflow),
        .st_sample_gap(st_sample_gap), .st_capture_active(st_capture_active),
        .st_write_timeout(st_write_timeout), .st_ring_full(st_ring_full),
        .st_idle(capture_idle_ui), .st_writer_state(st_writer_state),
        .st_armed(window_armed_ui), .st_trigger_overrun(window_overrun_ui)
    );

    wire [31:0] meta_waddr;
    wire [255:0] meta_wdata;
    wire meta_wareq, meta_wvalid, meta_wbusy, meta_wready;
    wire [31:0] fdma_raddr;
    wire [15:0] fdma_rsize;
    wire fdma_rareq, fdma_rready, fdma_rbusy, fdma_rvalid;
    wire [255:0] fdma_rdata;
    capture_ring_manager #(
        .SESSION_MODE(1), .WINDOW_MODE(1), .BLOCK_BYTES(5024), .BLOCK_COUNT(427236)
    ) u_ring_manager (
        .raw_xy_mode(window_mode_ui == 2), .write_error(write_error_ui),
        .clk(ui_clk), .rstn(capture_ui_rstn),
        .session_consumed(session_consumed[31:0]), .session_pause(session_pause_ui),
        .mailbox_idle(session_mailbox_idle), .produced_blocks(st_frame_wr_cnt),
        .capture_active(st_capture_active), .capture_idle(capture_idle_ui),
        .window_slot_bytes(window_slot_bytes_ui), .window_slot_count(window_slot_count_ui),
        .window_flags({window_raw_adc_ui, window_config_busy_ui, window_config_error_ui, window_overrun_ui, window_armed_ui}),
        .command_sequence(command_sequence_ui),
        .capture_faults({st_ring_full, st_write_timeout, st_sample_gap, st_fifo_overflow}),
        .consumed_blocks(consumed_blocks_ui), .ready(ring_ready_ui),
        .ack_error(ack_error), .read_timeout(mailbox_read_timeout),
        .write_timeout(mailbox_write_timeout),
        .meta_waddr(meta_waddr), .meta_wareq(meta_wareq), .meta_wdata(meta_wdata),
        .meta_wvalid(meta_wvalid), .meta_wbusy(meta_wbusy), .meta_wready(meta_wready),
        .fdma_raddr(fdma_raddr), .fdma_rareq(fdma_rareq), .fdma_rsize(fdma_rsize),
        .fdma_rready(fdma_rready), .fdma_rbusy(fdma_rbusy),
        .fdma_rdata(fdma_rdata), .fdma_rvalid(fdma_rvalid)
    );

    assign session_flags = {command_sequence_ui, write_error_ui, window_raw_adc_ui,
                            window_config_busy_ui, window_config_error_ui, window_overrun_ui,
                            window_armed_ui, mailbox_write_timeout, mailbox_read_timeout,
                            ack_error, st_ring_full, st_write_timeout, st_sample_gap,
                            st_fifo_overflow, !capture_idle_ui, st_capture_active, ring_ready_ui};
    capture_session_control #(.EXTENDED_CONFIG(1)) u_capture_session (
        .data_mode(window_mode_ui),
        .host_clk(pcie_axi_clk), .host_rstn(pcie_axi_rstn),
        .request(session_request), .request_payload(session_payload),
        .busy(session_busy), .response(session_response),
        .ui_clk(ui_clk), .ui_rstn(ui_rstn), .adc_clk(glblclk),
        .stopped(session_stopped), .capture_idle(capture_idle_ui),
        .cursor_idle(session_cursor_idle), .mailbox_idle(session_mailbox_idle),
        .ring_ready(ring_ready_ui), .produced(session_produced),
        .flags(session_flags), .samples(window_samples_ui), .delay_cycles(session_delay),
        .stride(window_slot_bytes_ui), .slots(window_slot_count_ui),
        .consumed(session_consumed), .valid_host(session_valid),
        .pause_ui(session_pause_ui), .clear_ui(session_clear_ui),
        .clear_host(session_clear_host), .clear_adc(session_clear_adc)
    );

    fdma_write_arbiter u_fdma_write_arbiter (
        .fdma_werror(fdma_werror), .data_werror(data_werror), .meta_werror(meta_werror),
        .clk(ui_clk), .rstn(ui_rstn),
        .data_waddr(data_waddr), .data_wsize(data_wsize), .data_wareq(data_wareq),
        .data_wdata(data_wdata), .data_wvalid(data_wvalid),
        .data_wbusy(data_wbusy), .data_wready(data_wready),
        .meta_waddr(meta_waddr), .meta_wareq(meta_wareq), .meta_wdata(meta_wdata),
        .meta_wvalid(meta_wvalid), .meta_wbusy(meta_wbusy), .meta_wready(meta_wready),
        .fdma_waddr(fdma_waddr), .fdma_wsize(fdma_wsize), .fdma_wareq(fdma_wareq),
        .fdma_wdata(fdma_wdata), .fdma_wvalid(fdma_wvalid),
        .fdma_wbusy(fdma_wbusy), .fdma_wready(fdma_wready)
    );

    clk_freq_meter u_freqm (
        .clk_ref  (ui_clk),
        .clk_tgt  (glblclk),
        .rstn_ref (ui_rstn),
        .ratio_q  (clk_ratio)
    );

    ila_fdma u_ila_ddr4 (
        .clk    (ui_clk),
        .probe0 ({st_ring_full, ack_error, mailbox_read_timeout, mailbox_write_timeout, ddr4_calib, ui_rstn, st_capture_active, st_fifo_overflow,
                  st_sample_gap, st_write_timeout, fdma_wareq, fdma_wvalid,
                  fdma_wready, fdma_wbusy, st_writer_state}),
        .probe1 ({fdma_wdata[31:0], fdma_waddr, fdma_wsize}),
        .probe2 ({clk_ratio, st_frame_wr_cnt}),
        .probe3 ({20'd0, write_error_ui, st_write_error, fifo_highwater_ui})
    );

    //---------------- PCIe 参考时钟和主机状态寄存器 ----------------
    wire        pcie_refclk_gt;
    wire        pcie_refclk;
    // 两路来自插槽的同一对 100 MHz 时钟。HROW 选择 00 时 ODIV2 不分频。
    IBUFDS_GTE4 #(
        .REFCLK_HROW_CK_SEL (2'b00)
    ) u_pcie_refclk (
        .I     (pcie_refclk_p),
        .IB    (pcie_refclk_n),
        .CEB   (1'b0),
        .O     (pcie_refclk_gt),
        .ODIV2 (pcie_refclk)
    );

    //-------------PCIe 状态观察：不依赖 XDMA 输出时钟-------------//
    // 板载 100 MHz 始终采样状态，PCIe 尚未建链时也能观察主机复位。
    // 两级同步器只驱动 LED，不反馈到 XDMA、DDR 或采集控制；配置初值为灭灯。
    wire                                pcie_user_lnk_up           ; // XDMA 输出的链路建立状态
    (* ASYNC_REG = "TRUE", SHREG_EXTRACT = "NO" *)
    reg                  [  1: 0]      pcie_link_led_sync  = 2'b00; // 链路状态两级同步，初值灭灯
    (* ASYNC_REG = "TRUE", SHREG_EXTRACT = "NO" *)
    reg                  [  1: 0]      pcie_perst_led_sync = 2'b00; // 主机复位电平两级同步，初值灭灯

    // 两路状态各自同步；任何 PCIe 复位或掉链均不会停止板载时钟上的观察。
    always @(posedge clk_100m_buf) begin
        pcie_link_led_sync  <= {pcie_link_led_sync[0],  pcie_user_lnk_up}; // 第二级给 LED1
        pcie_perst_led_sync <= {pcie_perst_led_sync[0], pcie_perst_n};     // 第二级给 LED2
    end

    // Bank64 沿用 1.8 V I/O；亮灯时释放引脚，由原理图中的 4.7 kΩ 上拉提供 1.2 V。
    // 灭灯时主动拉低，不向板上的 1.2 V 上拉电源反向灌入 1.8 V 电流。
    OBUFT u_pcie_link_led (
        .I                              (1'b0                       ), // 使能输出时拉低灭灯
        .T                              (pcie_link_led_sync[1]      ), // 链路建立时高阻释放，外部拉高亮灯
        .O                              (led_pcie_link              )  // LED1 的 MOS 栅极
    );

    OBUFT u_pcie_perst_led (
        .I                              (1'b0                       ), // 使能输出时拉低灭灯
        .T                              (pcie_perst_led_sync[1]     ), // PERST# 释放时高阻，外部拉高亮灯
        .O                              (led_pcie_reset_released    )  // LED2 的 MOS 栅极
    );

    //---------------- DDR4 / FDMA / XDMA 子系统（BD）----------------
    system_wrapper system_i (
        .pcie_refclk_gt        (pcie_refclk_gt),
        .pcie_refclk           (pcie_refclk),
        .pcie_axi_clk          (pcie_axi_clk),
        .pcie_axi_rstn         (pcie_axi_rstn),
        .pcie_7x_mgt_rtl_0_rxp (pcie_rxp),
        .pcie_7x_mgt_rtl_0_rxn (pcie_rxn),
        .pcie_7x_mgt_rtl_0_txp (pcie_txp),
        .pcie_7x_mgt_rtl_0_txn (pcie_txn),
        .reset_rtl_0           (pcie_perst_n),
        .user_lnk_up_0         (pcie_user_lnk_up), // 仅用于 LED 观察，不反馈到复位控制
        .capture_start_0       (capture_start_pcie),
        .capture_stop_0        (capture_stop_pcie),
        .window_samples_0     (window_samples_pcie),
        .trigger_delay_0      (trigger_delay_pcie),
        .session_request_0    (session_request),
        .session_payload_0    (session_payload),
        .session_busy_0       (session_busy),
        .session_response_0   (session_response),
        .capture_busy_0       (capture_busy_pcie || session_busy),
        .capture_ready_0      (capture_ready_pcie && session_valid),
        .capture_empty_0      (capture_empty_pcie),
        .capture_status_0     (capture_status_pcie),
        .capture_raw_adc_0    (capture_raw_adc_pcie),
        .capture_data_mode_0  (capture_data_mode_pcie),
        .O_fdma_werror_0      (fdma_werror),
        .usr_irq_req_0         (1'b0),     // 暂不产生用户中断

        .sysclk                 (clk_100m_buf),
        .sysrst_n               (ddr_sys_reset), // BD 保留旧端口名，实际 POLARITY 为 ACTIVE_HIGH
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














