`timescale 1ns / 1ps
/*******************************MILIANKE*******************************
*Company : MiLianKe Electronic Technology Co., Ltd.
*WebSite:https://www.milianke.com
*TechWeb:https://www.uisrc.com
*tmall-shop:https://milianke.tmall.com
*jd-shop:https://milianke.jd.com
*taobao-shop1: https://milianke.taobao.com
*Create Date: 2026/7/2
*Module Name:JESD204B_interface_Mod
*File Name:JESD204B_interface_Mod.v
*Description:JESD204B_interface_Mod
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

module JESD204B_interface_Mod( 
    input                               refclk                     ,// GT Reference Clock
    input                               rx_core_clk                ,
    input                               drpclk                     ,// DRP Clock input

    // Rx Ports
    input                               rx_reset                   ,
    input                               rx_sysref                  ,
    output                              rx_sync                    ,
    input                [   3: 0]      rxp                        ,
    input                [   3: 0]      rxn                        ,
    output                              rx_aresetn                 ,
    output               [   3: 0]      rx_start_of_frame          ,
    output               [   3: 0]      rx_end_of_frame            ,
    output               [  15: 0]      rx_frame_error             ,

    // Rx AXI-S interface
	output               [ 127: 0]      rx_tdata                   ,
    output                              rx_tvalid                  ,

    // AXI-Lite Control/Status
    input                               s_axi_aclk                 ,
    input                               s_axi_aresetn              ,
    input                [  11: 0]      s_axi_awaddr               ,
    input                               s_axi_awvalid              ,
    output                              s_axi_awready              ,
    input                [  31: 0]      s_axi_wdata                ,
    input                [   3: 0]      s_axi_wstrb                ,
    input                               s_axi_wvalid               ,
    output                              s_axi_wready               ,
    output               [   1: 0]      s_axi_bresp                ,
    output                              s_axi_bvalid               ,
    input                               s_axi_bready               ,
    input                [  11: 0]      s_axi_araddr               ,
    input                               s_axi_arvalid              ,
    output                              s_axi_arready              ,
    output               [  31: 0]      s_axi_rdata                ,
    output               [   1: 0]      s_axi_rresp                ,
    output                              s_axi_rvalid               ,
    input                               s_axi_rready                   
	);

/************************************************************************************/
    wire                                txoutclk                   ;
    wire                                rxoutclk                   ;
    wire                                rxencommaalign_i         ;
    wire                                rx_reset_done              ;
    wire                                rx_reset_gt                ;
    wire                 [  31: 0]      gt0_rxdata_i               ;
    wire                 [   3: 0]      gt0_rxcharisk_i            ;
    wire                 [   3: 0]      gt0_rxdisperr_i            ;
    wire                 [   3: 0]      gt0_rxnotintable_i         ;
    wire                 [   1: 0]      gt0_rxheader               ;
    wire                                gt0_rxmisalign             ;
    wire                                gt0_rxblock_sync           ;

    wire                 [  31: 0]      gt1_rxdata_i               ;
    wire                 [   3: 0]      gt1_rxcharisk_i            ;
    wire                 [   3: 0]      gt1_rxdisperr_i            ;
    wire                 [   3: 0]      gt1_rxnotintable_i         ;
    wire                 [   1: 0]      gt1_rxheader               ;
    wire                                gt1_rxmisalign             ;
    wire                                gt1_rxblock_sync           ;

    wire                 [  31: 0]      gt2_rxdata_i               ;
    wire                 [   3: 0]      gt2_rxcharisk_i            ;
    wire                 [   3: 0]      gt2_rxdisperr_i            ;
    wire                 [   3: 0]      gt2_rxnotintable_i         ;
    wire                 [   1: 0]      gt2_rxheader               ;
    wire                                gt2_rxmisalign             ;
    wire                                gt2_rxblock_sync           ;

    wire                 [  31: 0]      gt3_rxdata_i               ;
    wire                 [   3: 0]      gt3_rxcharisk_i            ;
    wire                 [   3: 0]      gt3_rxdisperr_i            ;
    wire                 [   3: 0]      gt3_rxnotintable_i         ;
    wire                 [   1: 0]      gt3_rxheader               ;
    wire                                gt3_rxmisalign             ;
    wire                                gt3_rxblock_sync           ;

    wire                                gt_powergood               ;
    wire                 [   3: 0]      rx_start_of_multiframe     ;


//*******************************************
// JESD204 Core
//*******************************************
    jesd204c_0 jesd204c_rx_inst (
        .s_axi_aclk                         (s_axi_aclk                ),// input wire s_axi_aclk
        .s_axi_aresetn                      (s_axi_aresetn             ),// input wire s_axi_aresetn
        .s_axi_awaddr                       (s_axi_awaddr              ),// input wire [11 : 0] s_axi_awaddr
        .s_axi_awvalid                      (s_axi_awvalid             ),// input wire s_axi_awvalid
        .s_axi_awready                      (s_axi_awready             ),// output wire s_axi_awready
        .s_axi_wdata                        (s_axi_wdata               ),// input wire [31 : 0] s_axi_wdata
        .s_axi_wstrb                        (s_axi_wstrb               ),// input wire [3 : 0] s_axi_wstrb
        .s_axi_wvalid                       (s_axi_wvalid              ),// input wire s_axi_wvalid
        .s_axi_wready                       (s_axi_wready              ),// output wire s_axi_wready
        .s_axi_bresp                        (s_axi_bresp               ),// output wire [1 : 0] s_axi_bresp
        .s_axi_bvalid                       (s_axi_bvalid              ),// output wire s_axi_bvalid
        .s_axi_bready                       (s_axi_bready              ),// input wire s_axi_bready
        .s_axi_araddr                       (s_axi_araddr              ),// input wire [11 : 0] s_axi_araddr
        .s_axi_arvalid                      (s_axi_arvalid             ),// input wire s_axi_arvalid
        .s_axi_arready                      (s_axi_arready             ),// output wire s_axi_arready
        .s_axi_rdata                        (s_axi_rdata               ),// output wire [31 : 0] s_axi_rdata
        .s_axi_rresp                        (s_axi_rresp               ),// output wire [1 : 0] s_axi_rresp
        .s_axi_rvalid                       (s_axi_rvalid              ),// output wire s_axi_rvalid
        .s_axi_rready                       (s_axi_rready              ),// input wire s_axi_rready
    
        .rx_core_clk                        (rx_core_clk               ),// input wire rx_core_clk
        .rx_core_reset                      ('b0                       ),// input wire rx_core_reset
        .rx_sysref                          (rx_sysref                 ),// input wire rx_sysref
        .irq                                (                          ),// output wire irq
        .rx_tdata                           (rx_tdata                  ),// output wire [127 : 0] rx_tdata
        .rx_tvalid                          (rx_tvalid                 ),// output wire rx_tvalid
        .rx_aresetn                         (rx_aresetn                ),// output wire rx_aresetn

        .rx_sof                             (rx_start_of_frame         ),// output wire [3 : 0] rx_sof
        .rx_somf                            (rx_start_of_multiframe    ),// output wire [3 : 0] rx_somf
        .rx_frm_err                         (rx_frame_error            ),// output wire [15 : 0] rx_frm_err

        .rx_sync                            (rx_sync                   ),// output wire rx_sync
        .encommaalign                       (rxencommaalign_i          ),// output wire encommaalign
        .rx_reset_gt                        (rx_reset_gt               ),// output wire rx_reset_gt
        .rx_reset_done                      (rx_reset_done             ),// input wire rx_reset_done

        //为了方便PCB走线，子卡硬件设计时，颠倒了通道顺序，这里相关信号进行颠倒，使通道正确对应
        .gt0_rxdata                         (gt1_rxdata_i              ),// input wire [63 : 0] gt0_rxdata
        .gt0_rxcharisk                      (gt1_rxcharisk_i           ),// input wire [3 : 0] gt0_rxcharisk
        .gt0_rxdisperr                      (gt1_rxdisperr_i           ),// input wire [3 : 0] gt0_rxdisperr
        .gt0_rxnotintable                   (gt1_rxnotintable_i        ),// input wire [3 : 0] gt0_rxnotintable
        .gt0_rxheader                       (gt1_rxheader              ),// input wire [1 : 0] gt0_rxheader
        .gt0_rxmisalign                     (gt1_rxmisalign            ),// input wire gt0_rxmisalign
        .gt0_rxblock_sync                   (gt1_rxblock_sync          ),// input wire gt0_rxblock_sync
        .gt1_rxdata                         (gt2_rxdata_i              ),// input wire [63 : 0] gt1_rxdata
        .gt1_rxcharisk                      (gt2_rxcharisk_i           ),// input wire [3 : 0] gt1_rxcharisk
        .gt1_rxdisperr                      (gt2_rxdisperr_i           ),// input wire [3 : 0] gt1_rxdisperr
        .gt1_rxnotintable                   (gt2_rxnotintable_i        ),// input wire [3 : 0] gt1_rxnotintable
        .gt1_rxheader                       (gt2_rxheader              ),// input wire [1 : 0] gt1_rxheader
        .gt1_rxmisalign                     (gt2_rxmisalign            ),// input wire gt1_rxmisalign
        .gt1_rxblock_sync                   (gt2_rxblock_sync          ),// input wire gt1_rxblock_sync
        .gt2_rxdata                         (gt0_rxdata_i              ),// input wire [63 : 0] gt2_rxdata
        .gt2_rxcharisk                      (gt0_rxcharisk_i           ),// input wire [3 : 0] gt2_rxcharisk
        .gt2_rxdisperr                      (gt0_rxdisperr_i           ),// input wire [3 : 0] gt2_rxdisperr
        .gt2_rxnotintable                   (gt0_rxnotintable_i        ),// input wire [3 : 0] gt2_rxnotintable
        .gt2_rxheader                       (gt0_rxheader              ),// input wire [1 : 0] gt2_rxheader
        .gt2_rxmisalign                     (gt0_rxmisalign            ),// input wire gt2_rxmisalign
        .gt2_rxblock_sync                   (gt0_rxblock_sync          ),// input wire gt2_rxblock_sync
        .gt3_rxdata                         (gt3_rxdata_i              ),// input wire [63 : 0] gt3_rxdata
        .gt3_rxcharisk                      (gt3_rxcharisk_i           ),// input wire [3 : 0] gt3_rxcharisk
        .gt3_rxdisperr                      (gt3_rxdisperr_i           ),// input wire [3 : 0] gt3_rxdisperr
        .gt3_rxnotintable                   (gt3_rxnotintable_i        ),// input wire [3 : 0] gt3_rxnotintable
        .gt3_rxheader                       (gt3_rxheader              ),// input wire [1 : 0] gt3_rxheader
        .gt3_rxmisalign                     (gt3_rxmisalign            ),// input wire gt3_rxmisalign
        .gt3_rxblock_sync                   (gt3_rxblock_sync          ) // input wire gt3_rxblock_sync
    );
 
//------------------------------------------------------------
// Instantiate the JESD204 PHY core
//------------------------------------------------------------
    jesd204b_phy_rx jesd204b_phy_rx_inst (
        .qpll0_refclk                       (refclk                    ),// input wire qpll0_refclk
        .drpclk                             (drpclk                    ),// input wire drpclk

        .tx_reset_gt                        (rx_reset_gt               ),// input wire tx_reset_gt
        .rx_reset_gt                        (rx_reset_gt               ),// input wire rx_reset_gt
        .tx_sys_reset                       (rx_reset                  ),// input wire tx_sys_reset
        .rx_sys_reset                       (rx_reset                  ),// input wire rx_sys_reset

        .txp_out                            (                          ),// output wire [3 : 0] txp_out
        .txn_out                            (                          ),// output wire [3 : 0] txn_out
        .rxp_in                             (rxp                       ),// input wire [3 : 0] rxp_in
        .rxn_in                             (rxn                       ),// input wire [3 : 0] rxn_in
        .tx_core_clk                        (rx_core_clk               ),// input wire tx_core_clk
        .rx_core_clk                        (rx_core_clk               ),// input wire rx_core_clk
        .txoutclk                           (txoutclk                  ),// output wire txoutclk
        .rxoutclk                           (rxoutclk                  ),// output wire rxoutclk

        .gt0_txdata                         ('b0                       ),// input wire [63 : 0] gt0_txdata
        .gt0_txcharisk                      ('b0                       ),// input wire [3 : 0] gt0_txcharisk
        .gt0_txheader                       ('b0                       ),// input wire [1 : 0] gt0_txheader
        .gt1_txdata                         ('b0                       ),// input wire [63 : 0] gt1_txdata
        .gt1_txcharisk                      ('b0                       ),// input wire [3 : 0] gt1_txcharisk
        .gt1_txheader                       ('b0                       ),// input wire [1 : 0] gt1_txheader
        .gt2_txdata                         ('b0                       ),// input wire [63 : 0] gt2_txdata
        .gt2_txcharisk                      ('b0                       ),// input wire [3 : 0] gt2_txcharisk
        .gt2_txheader                       ('b0                       ),// input wire [1 : 0] gt2_txheader
        .gt3_txdata                         ('b0                       ),// input wire [63 : 0] gt3_txdata
        .gt3_txcharisk                      ('b0                       ),// input wire [3 : 0] gt3_txcharisk
        .gt3_txheader                       ('b0                       ),// input wire [1 : 0] gt3_txheader
        .tx_reset_done                      (                          ),// output wire tx_reset_done

        .gt_powergood                       (gt_powergood              ),// output wire gt_powergood

        .gt0_rxdata                         (gt0_rxdata_i              ),// output wire [63 : 0] gt0_rxdata
        .gt0_rxcharisk                      (gt0_rxcharisk_i           ),// output wire [3 : 0] gt0_rxcharisk
        .gt0_rxdisperr                      (gt0_rxdisperr_i           ),// output wire [3 : 0] gt0_rxdisperr
        .gt0_rxnotintable                   (gt0_rxnotintable_i        ),// output wire [3 : 0] gt0_rxnotintable
        .gt0_rxheader                       (gt0_rxheader              ),// output wire [1 : 0] gt0_rxheader
        .gt0_rxmisalign                     (gt0_rxmisalign            ),// output wire gt0_rxmisalign
        .gt0_rxblock_sync                   (gt0_rxblock_sync          ),// output wire gt0_rxblock_sync
        .gt1_rxdata                         (gt1_rxdata_i              ),// output wire [63 : 0] gt1_rxdata
        .gt1_rxcharisk                      (gt1_rxcharisk_i           ),// output wire [3 : 0] gt1_rxcharisk
        .gt1_rxdisperr                      (gt1_rxdisperr_i           ),// output wire [3 : 0] gt1_rxdisperr
        .gt1_rxnotintable                   (gt1_rxnotintable_i        ),// output wire [3 : 0] gt1_rxnotintable
        .gt1_rxheader                       (gt1_rxheader              ),// output wire [1 : 0] gt1_rxheader
        .gt1_rxmisalign                     (gt1_rxmisalign            ),// output wire gt1_rxmisalign
        .gt1_rxblock_sync                   (gt1_rxblock_sync          ),// output wire gt1_rxblock_sync
        .gt2_rxdata                         (gt2_rxdata_i              ),// output wire [63 : 0] gt2_rxdata
        .gt2_rxcharisk                      (gt2_rxcharisk_i           ),// output wire [3 : 0] gt2_rxcharisk
        .gt2_rxdisperr                      (gt2_rxdisperr_i           ),// output wire [3 : 0] gt2_rxdisperr
        .gt2_rxnotintable                   (gt2_rxnotintable_i        ),// output wire [3 : 0] gt2_rxnotintable
        .gt2_rxheader                       (gt2_rxheader              ),// output wire [1 : 0] gt2_rxheader
        .gt2_rxmisalign                     (gt2_rxmisalign            ),// output wire gt2_rxmisalign
        .gt2_rxblock_sync                   (gt2_rxblock_sync          ),// output wire gt2_rxblock_sync
        .gt3_rxdata                         (gt3_rxdata_i              ),// output wire [63 : 0] gt3_rxdata
        .gt3_rxcharisk                      (gt3_rxcharisk_i           ),// output wire [3 : 0] gt3_rxcharisk
        .gt3_rxdisperr                      (gt3_rxdisperr_i           ),// output wire [3 : 0] gt3_rxdisperr
        .gt3_rxnotintable                   (gt3_rxnotintable_i        ),// output wire [3 : 0] gt3_rxnotintable
        .gt3_rxheader                       (gt3_rxheader              ),// output wire [1 : 0] gt3_rxheader
        .gt3_rxmisalign                     (gt3_rxmisalign            ),// output wire gt3_rxmisalign
        .gt3_rxblock_sync                   (gt3_rxblock_sync          ),// output wire gt3_rxblock_sync
        .rx_reset_done                      (rx_reset_done             ),// output wire rx_reset_done

        .rxencommaalign                     (rxencommaalign_i          ),// input wire rxencommaalign
        .common0_qpll0_clk_out              (                          ),// output wire common0_qpll0_clk_out
        .common0_qpll0_refclk_out           (                          ),// output wire common0_qpll0_refclk_out
        .common0_qpll0_lock_out             (                          ) // output wire common0_qpll0_lock_out
    );

endmodule
