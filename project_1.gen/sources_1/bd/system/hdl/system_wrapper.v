//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2026 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2026.1 (win64) Build 6511674 Tue Jun 16 11:02:23 MDT 2026
//Date        : Sat Dec  5 15:54:32 2026
//Host        : happy running 64-bit major release  (build 9200)
//Command     : generate_target system_wrapper.bd
//Design      : system_wrapper
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

module system_wrapper
   (O_fdma_werror_0,
    S_FDMA_0_i_fdma_raddr,
    S_FDMA_0_i_fdma_rareq,
    S_FDMA_0_i_fdma_rready,
    S_FDMA_0_i_fdma_rsize,
    S_FDMA_0_i_fdma_waddr,
    S_FDMA_0_i_fdma_wareq,
    S_FDMA_0_i_fdma_wdata,
    S_FDMA_0_i_fdma_wsize,
    S_FDMA_0_i_fdma_wvalid,
    S_FDMA_0_o_fdma_rbusy,
    S_FDMA_0_o_fdma_rdata,
    S_FDMA_0_o_fdma_rvalid,
    S_FDMA_0_o_fdma_wbusy,
    S_FDMA_0_o_fdma_wready,
    capture_busy_0,
    capture_data_mode_0,
    capture_empty_0,
    capture_raw_adc_0,
    capture_ready_0,
    capture_start_0,
    capture_status_0,
    capture_stop_0,
    ddr4_rtl_0_act_n,
    ddr4_rtl_0_adr,
    ddr4_rtl_0_ba,
    ddr4_rtl_0_bg,
    ddr4_rtl_0_ck_c,
    ddr4_rtl_0_ck_t,
    ddr4_rtl_0_cke,
    ddr4_rtl_0_cs_n,
    ddr4_rtl_0_dm_n,
    ddr4_rtl_0_dq,
    ddr4_rtl_0_dqs_c,
    ddr4_rtl_0_dqs_t,
    ddr4_rtl_0_odt,
    ddr4_rtl_0_reset_n,
    fdma_rstn,
    msi_enable_0,
    msi_vector_width_0,
    pcie_7x_mgt_rtl_0_rxn,
    pcie_7x_mgt_rtl_0_rxp,
    pcie_7x_mgt_rtl_0_txn,
    pcie_7x_mgt_rtl_0_txp,
    pcie_axi_clk,
    pcie_axi_rstn,
    pcie_refclk,
    pcie_refclk_gt,
    reset_rtl_0,
    session_busy_0,
    session_payload_0,
    session_request_0,
    session_response_0,
    sysclk,
    sysrst_n,
    trigger_delay_0,
    ui_clk,
    user_lnk_up_0,
    usr_irq_ack_0,
    usr_irq_req_0,
    window_samples_0);
  output O_fdma_werror_0;
  input [31:0]S_FDMA_0_i_fdma_raddr;
  input S_FDMA_0_i_fdma_rareq;
  input S_FDMA_0_i_fdma_rready;
  input [15:0]S_FDMA_0_i_fdma_rsize;
  input [31:0]S_FDMA_0_i_fdma_waddr;
  input S_FDMA_0_i_fdma_wareq;
  input [255:0]S_FDMA_0_i_fdma_wdata;
  input [15:0]S_FDMA_0_i_fdma_wsize;
  input S_FDMA_0_i_fdma_wvalid;
  output S_FDMA_0_o_fdma_rbusy;
  output [255:0]S_FDMA_0_o_fdma_rdata;
  output S_FDMA_0_o_fdma_rvalid;
  output S_FDMA_0_o_fdma_wbusy;
  output S_FDMA_0_o_fdma_wready;
  input capture_busy_0;
  output [31:0]capture_data_mode_0;
  input capture_empty_0;
  output capture_raw_adc_0;
  input capture_ready_0;
  output capture_start_0;
  input [31:0]capture_status_0;
  output capture_stop_0;
  output ddr4_rtl_0_act_n;
  output [16:0]ddr4_rtl_0_adr;
  output [1:0]ddr4_rtl_0_ba;
  output [0:0]ddr4_rtl_0_bg;
  output [0:0]ddr4_rtl_0_ck_c;
  output [0:0]ddr4_rtl_0_ck_t;
  output [0:0]ddr4_rtl_0_cke;
  output [0:0]ddr4_rtl_0_cs_n;
  inout [3:0]ddr4_rtl_0_dm_n;
  inout [31:0]ddr4_rtl_0_dq;
  inout [3:0]ddr4_rtl_0_dqs_c;
  inout [3:0]ddr4_rtl_0_dqs_t;
  output [0:0]ddr4_rtl_0_odt;
  output ddr4_rtl_0_reset_n;
  output fdma_rstn;
  output msi_enable_0;
  output [2:0]msi_vector_width_0;
  input [7:0]pcie_7x_mgt_rtl_0_rxn;
  input [7:0]pcie_7x_mgt_rtl_0_rxp;
  output [7:0]pcie_7x_mgt_rtl_0_txn;
  output [7:0]pcie_7x_mgt_rtl_0_txp;
  output pcie_axi_clk;
  output pcie_axi_rstn;
  input pcie_refclk;
  input pcie_refclk_gt;
  input reset_rtl_0;
  input session_busy_0;
  output [231:0]session_payload_0;
  output session_request_0;
  input [895:0]session_response_0;
  input sysclk;
  input sysrst_n;
  output [31:0]trigger_delay_0;
  output ui_clk;
  output user_lnk_up_0;
  output [0:0]usr_irq_ack_0;
  input [0:0]usr_irq_req_0;
  output [31:0]window_samples_0;

  wire O_fdma_werror_0;
  wire [31:0]S_FDMA_0_i_fdma_raddr;
  wire S_FDMA_0_i_fdma_rareq;
  wire S_FDMA_0_i_fdma_rready;
  wire [15:0]S_FDMA_0_i_fdma_rsize;
  wire [31:0]S_FDMA_0_i_fdma_waddr;
  wire S_FDMA_0_i_fdma_wareq;
  wire [255:0]S_FDMA_0_i_fdma_wdata;
  wire [15:0]S_FDMA_0_i_fdma_wsize;
  wire S_FDMA_0_i_fdma_wvalid;
  wire S_FDMA_0_o_fdma_rbusy;
  wire [255:0]S_FDMA_0_o_fdma_rdata;
  wire S_FDMA_0_o_fdma_rvalid;
  wire S_FDMA_0_o_fdma_wbusy;
  wire S_FDMA_0_o_fdma_wready;
  wire capture_busy_0;
  wire [31:0]capture_data_mode_0;
  wire capture_empty_0;
  wire capture_raw_adc_0;
  wire capture_ready_0;
  wire capture_start_0;
  wire [31:0]capture_status_0;
  wire capture_stop_0;
  wire ddr4_rtl_0_act_n;
  wire [16:0]ddr4_rtl_0_adr;
  wire [1:0]ddr4_rtl_0_ba;
  wire [0:0]ddr4_rtl_0_bg;
  wire [0:0]ddr4_rtl_0_ck_c;
  wire [0:0]ddr4_rtl_0_ck_t;
  wire [0:0]ddr4_rtl_0_cke;
  wire [0:0]ddr4_rtl_0_cs_n;
  wire [3:0]ddr4_rtl_0_dm_n;
  wire [31:0]ddr4_rtl_0_dq;
  wire [3:0]ddr4_rtl_0_dqs_c;
  wire [3:0]ddr4_rtl_0_dqs_t;
  wire [0:0]ddr4_rtl_0_odt;
  wire ddr4_rtl_0_reset_n;
  wire fdma_rstn;
  wire msi_enable_0;
  wire [2:0]msi_vector_width_0;
  wire [7:0]pcie_7x_mgt_rtl_0_rxn;
  wire [7:0]pcie_7x_mgt_rtl_0_rxp;
  wire [7:0]pcie_7x_mgt_rtl_0_txn;
  wire [7:0]pcie_7x_mgt_rtl_0_txp;
  wire pcie_axi_clk;
  wire pcie_axi_rstn;
  wire pcie_refclk;
  wire pcie_refclk_gt;
  wire reset_rtl_0;
  wire session_busy_0;
  wire [231:0]session_payload_0;
  wire session_request_0;
  wire [895:0]session_response_0;
  wire sysclk;
  wire sysrst_n;
  wire [31:0]trigger_delay_0;
  wire ui_clk;
  wire user_lnk_up_0;
  wire [0:0]usr_irq_ack_0;
  wire [0:0]usr_irq_req_0;
  wire [31:0]window_samples_0;

  system system_i
       (.O_fdma_werror_0(O_fdma_werror_0),
        .S_FDMA_0_i_fdma_raddr(S_FDMA_0_i_fdma_raddr),
        .S_FDMA_0_i_fdma_rareq(S_FDMA_0_i_fdma_rareq),
        .S_FDMA_0_i_fdma_rready(S_FDMA_0_i_fdma_rready),
        .S_FDMA_0_i_fdma_rsize(S_FDMA_0_i_fdma_rsize),
        .S_FDMA_0_i_fdma_waddr(S_FDMA_0_i_fdma_waddr),
        .S_FDMA_0_i_fdma_wareq(S_FDMA_0_i_fdma_wareq),
        .S_FDMA_0_i_fdma_wdata(S_FDMA_0_i_fdma_wdata),
        .S_FDMA_0_i_fdma_wsize(S_FDMA_0_i_fdma_wsize),
        .S_FDMA_0_i_fdma_wvalid(S_FDMA_0_i_fdma_wvalid),
        .S_FDMA_0_o_fdma_rbusy(S_FDMA_0_o_fdma_rbusy),
        .S_FDMA_0_o_fdma_rdata(S_FDMA_0_o_fdma_rdata),
        .S_FDMA_0_o_fdma_rvalid(S_FDMA_0_o_fdma_rvalid),
        .S_FDMA_0_o_fdma_wbusy(S_FDMA_0_o_fdma_wbusy),
        .S_FDMA_0_o_fdma_wready(S_FDMA_0_o_fdma_wready),
        .capture_busy_0(capture_busy_0),
        .capture_data_mode_0(capture_data_mode_0),
        .capture_empty_0(capture_empty_0),
        .capture_raw_adc_0(capture_raw_adc_0),
        .capture_ready_0(capture_ready_0),
        .capture_start_0(capture_start_0),
        .capture_status_0(capture_status_0),
        .capture_stop_0(capture_stop_0),
        .ddr4_rtl_0_act_n(ddr4_rtl_0_act_n),
        .ddr4_rtl_0_adr(ddr4_rtl_0_adr),
        .ddr4_rtl_0_ba(ddr4_rtl_0_ba),
        .ddr4_rtl_0_bg(ddr4_rtl_0_bg),
        .ddr4_rtl_0_ck_c(ddr4_rtl_0_ck_c),
        .ddr4_rtl_0_ck_t(ddr4_rtl_0_ck_t),
        .ddr4_rtl_0_cke(ddr4_rtl_0_cke),
        .ddr4_rtl_0_cs_n(ddr4_rtl_0_cs_n),
        .ddr4_rtl_0_dm_n(ddr4_rtl_0_dm_n),
        .ddr4_rtl_0_dq(ddr4_rtl_0_dq),
        .ddr4_rtl_0_dqs_c(ddr4_rtl_0_dqs_c),
        .ddr4_rtl_0_dqs_t(ddr4_rtl_0_dqs_t),
        .ddr4_rtl_0_odt(ddr4_rtl_0_odt),
        .ddr4_rtl_0_reset_n(ddr4_rtl_0_reset_n),
        .fdma_rstn(fdma_rstn),
        .msi_enable_0(msi_enable_0),
        .msi_vector_width_0(msi_vector_width_0),
        .pcie_7x_mgt_rtl_0_rxn(pcie_7x_mgt_rtl_0_rxn),
        .pcie_7x_mgt_rtl_0_rxp(pcie_7x_mgt_rtl_0_rxp),
        .pcie_7x_mgt_rtl_0_txn(pcie_7x_mgt_rtl_0_txn),
        .pcie_7x_mgt_rtl_0_txp(pcie_7x_mgt_rtl_0_txp),
        .pcie_axi_clk(pcie_axi_clk),
        .pcie_axi_rstn(pcie_axi_rstn),
        .pcie_refclk(pcie_refclk),
        .pcie_refclk_gt(pcie_refclk_gt),
        .reset_rtl_0(reset_rtl_0),
        .session_busy_0(session_busy_0),
        .session_payload_0(session_payload_0),
        .session_request_0(session_request_0),
        .session_response_0(session_response_0),
        .sysclk(sysclk),
        .sysrst_n(sysrst_n),
        .trigger_delay_0(trigger_delay_0),
        .ui_clk(ui_clk),
        .user_lnk_up_0(user_lnk_up_0),
        .usr_irq_ack_0(usr_irq_ack_0),
        .usr_irq_req_0(usr_irq_req_0),
        .window_samples_0(window_samples_0));
endmodule
