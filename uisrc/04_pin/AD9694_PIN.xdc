set_property PACKAGE_PIN V24 [get_ports sys_clk_p]
set_property IOSTANDARD DIFF_SSTL135 [get_ports sys_clk_p]
# 100 MHz 板卡时钟：同时供 clk_wiz_0 和 DDR4 MIG(c0_sys_clk_i)。
# 没有这条 create_clock，clk_wiz 输出和 MIG MMCM 派生的 ui_clk(333.25MHz) 全部不参与时序分析！
create_clock -period 10.000 -name sys_clk_100m [get_ports sys_clk_p]

# 注：跨时钟域的 set_clock_groups 放在 CDC_ASYNC.xdc（PROCESSING_ORDER=LATE），
# 因为本文件解析阶段时钟还没创建完，在这里 get_clocks 会全部落空。

set_property -dict { PACKAGE_PIN Y15  IOSTANDARD LVDS_25} [get_ports  jesd_clk_p];
set_property -dict { PACKAGE_PIN AA15 IOSTANDARD LVDS_25} [get_ports  jesd_clk_n]; 
create_clock -period 4.000 -name jesd_sys_clk [get_ports jesd_clk_p];
set_property -dict { PACKAGE_PIN AA14 IOSTANDARD LVDS_25} [get_ports  jesd_sysref_p];
set_property -dict { PACKAGE_PIN AB14 IOSTANDARD LVDS_25} [get_ports  jesd_sysref_n]; 

set_property PACKAGE_PIN K7    [get_ports {GTH_REFCLK_P}];
# 250 MHz GT 参考钟：有 60 个 fabric 寄存器挂在这个根时钟下（复位同步等），
# 之前没约束，补上避免这 60 个寄存器不参与时序分析。
create_clock -period 4.000 -name gth_refclk [get_ports GTH_REFCLK_P];
set_property PACKAGE_PIN D2    [get_ports {GTH_RXP[0]}];
set_property PACKAGE_PIN C4    [get_ports {GTH_RXP[1]}];
set_property PACKAGE_PIN B2    [get_ports {GTH_RXP[2]}];
set_property PACKAGE_PIN A4    [get_ports {GTH_RXP[3]}];

set_property -dict { PACKAGE_PIN Y16   IOSTANDARD  LVCMOS18 }  [get_ports  LMK04828_SPI_RESET];
set_property -dict { PACKAGE_PIN W16   IOSTANDARD  LVCMOS18 }  [get_ports  LMK04828_SYNC];
set_property -dict { PACKAGE_PIN AC14  IOSTANDARD  LVCMOS18 }  [get_ports  LMK04828_SPI_CS];
set_property -dict { PACKAGE_PIN AA13  IOSTANDARD  LVCMOS18 }  [get_ports  LMK04828_SPI_CLK];
set_property -dict { PACKAGE_PIN Y13   IOSTANDARD  LVCMOS18 }  [get_ports  LMK04828_SPI_SDIO];
set_property -dict { PACKAGE_PIN W13   IOSTANDARD  LVCMOS18 }  [get_ports  LMK04828_LD1];
set_property -dict { PACKAGE_PIN W12   IOSTANDARD  LVCMOS18 }  [get_ports  LMK04828_LD2];

set_property -dict { PACKAGE_PIN AC26  IOSTANDARD  LVCMOS18  }  [get_ports  AD9694_SYNC1_P];
#set_property -dict { PACKAGE_PIN AD26  IOSTANDARD  LVDS  }  [get_ports  AD9694_SYNC1_N];
set_property -dict { PACKAGE_PIN AD13  IOSTANDARD  LVCMOS18  }  [get_ports  AD9694_SYNC2_P];
#set_property -dict { PACKAGE_PIN AD14  IOSTANDARD  LVDS  }  [get_ports  AD9694_SYNC2_N];

#set_property -dict { PACKAGE_PIN AC26  IOSTANDARD  LVDS  }  [get_ports  AD9694_SYNC1_P];
#set_property -dict { PACKAGE_PIN AD26  IOSTANDARD  LVDS  }  [get_ports  AD9694_SYNC1_N];
#set_property -dict { PACKAGE_PIN AD13  IOSTANDARD  LVDS  }  [get_ports  AD9694_SYNC2_P];
#set_property -dict { PACKAGE_PIN AD14  IOSTANDARD  LVDS  }  [get_ports  AD9694_SYNC2_N];

set_property -dict { PACKAGE_PIN W14   IOSTANDARD  LVCMOS18 }  [get_ports  AD9694_SPI_SCLK];
set_property -dict { PACKAGE_PIN AF13  IOSTANDARD  LVCMOS18 }  [get_ports  AD9694_SPI_SDIO];
set_property -dict { PACKAGE_PIN W15   IOSTANDARD  LVCMOS18 }  [get_ports  AD9694_SPI_CS];
set_property -dict { PACKAGE_PIN AF15  IOSTANDARD  LVCMOS18 }  [get_ports  AD9694_SPI_PDWN];
# 子卡J8 -> FMC C22/LA18_P_CC -> AC13，Bank84沿用现有LVCMOS18。
# 上板前核对J17实际1.8V及发生器SYNC在49.9ohm终端下的电平，不接5V。
set_property -dict {PACKAGE_PIN AC13 IOSTANDARD LVCMOS18} [get_ports sync_fpga]
