/*******************************MILIANKE*******************************
*Company : MiLianKe Electronic Technology Co., Ltd.
*WebSite:https://www.milianke.com
*TechWeb:https://www.uisrc.com
*tmall-shop:https://milianke.tmall.com
*jd-shop:https://milianke.jd.com
*taobao-shop1: https://milianke.taobao.com
*Create Date: 2026/7/1
*Module Name:ui_jesd204b_clock_management
*File Name:ui_jesd204b_clock_management.v
*Description:jesd204b_clock_management_MLK_FMC_DAQ500M_card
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

//////////////////////////////////////////////////////////////////////////////////
//根据xilinx手册，时钟方案采用glbclk与refclk独立
//jesd_clk_pn----glbclk(rx_core_clk)
//gth_refclk_pn----refclk
//jesd_sysref_pn----sysref
//fpga芯片的原语版本不同，本部分的原因需根据fpga芯片支持的原语进行替换
//本模版适用的芯片为KU5P
//////////////////////////////////////////////////////////////////////////////////
module ui_jesd204b_clock_management(
    input                               jesd_clk_p                 ,//glbclk 来自子卡的lmk 250mhz
    input                               jesd_clk_n                 ,
    input                               GTH_REFCLK_P               ,//refclk 用于物理层的GT 来自lmk 250mhz
    input                               GTH_REFCLK_N               ,
    input                               jesd_sysref_p              ,//子类1同步 脉冲模式 来自lmk 7.8125mhz
    input                               jesd_sysref_n              ,
    output                              glblclk                    ,
    output                              refclk                     ,
    output                              sysref                      
    );

/*******************************************glbclk**************************************************/
    //差分转单端---BUFG
    wire                                glblclk_in                  ;
    IBUFDS IBUFDS_insta (
        .O                                  (glblclk_in                ),// Buffer output
        .I                                  (jesd_clk_p                ),// Diff_p buffer input (connect directly to top-level port)
        .IB                                 (jesd_clk_n                ) // Diff_n buffer input (connect directly to top-level port)
    );
    BUFG BUFG_inst2 (
        .O                                  (glblclk                   ),// 1-bit output: Clock output
        .I                                  (glblclk_in                ) // 1-bit input: Clock input
    );

/****************************************************************************************************/

/*******************************************refclk**************************************************/
    IBUFDS_GTE4 #(
        .REFCLK_EN_TX_PATH                  (1'b0                      ),// Refer to Transceiver User Guide.
        .REFCLK_HROW_CK_SEL                 (2'b00                     ),// Refer to Transceiver User Guide.
        .REFCLK_ICNTL_RX                    (2'b00                     ) // Refer to Transceiver User Guide.
    )
    IBUFDS_GTE4_inst (
        .O                                  (refclk                    ),// 1-bit output: Refer to Transceiver User Guide.
        .ODIV2                              (                          ),// 1-bit output: Refer to Transceiver User Guide.
        .CEB                                ('b0                       ),// 1-bit input: Refer to Transceiver User Guide.
        .I                                  (GTH_REFCLK_P              ),// 1-bit input: Refer to Transceiver User Guide.
        .IB                                 (GTH_REFCLK_N              ) // 1-bit input: Refer to Transceiver User Guide.
    );

/****************************************************************************************************/

/*******************************************sysref**************************************************/
    reg                                 jesd_sysref                 ;
    wire                                jesd_sysref_buf             ;
        
    IBUFDS IBUFDS_inst (
        .O                                  (jesd_sysref_buf           ),// Buffer output
        .I                                  (jesd_sysref_p             ),// Diff_p buffer input (connect directly to top-level port)
        .IB                                 (jesd_sysref_n             ) // Diff_n buffer input (connect directly to top-level port)
    );

    always @ (posedge glblclk)	begin
        jesd_sysref<=jesd_sysref_buf;
    end

    assign sysref = jesd_sysref;
/****************************************************************************************************/

endmodule
