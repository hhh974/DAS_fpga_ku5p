# PCIe slot reference clock, GTY Quad 225 REFCLK0, 100 MHz.
set_property PACKAGE_PIN V7 [get_ports pcie_refclk_p]
set_property PACKAGE_PIN V6 [get_ports pcie_refclk_n]
create_clock -name pcie_refclk_100m -period 10.000 [get_ports pcie_refclk_p]

# Active-low slot reset after the board's 1.2 V level shifter.
set_property -dict {PACKAGE_PIN T19 IOSTANDARD LVCMOS12} [get_ports pcie_perst_n]
# PERST# 是主机异步复位输入，内部释放同步由 XDMA/PCIe IP 完成；不是同步数据输入。
set_false_path -from [get_ports pcie_perst_n]

# PCIe lane 0, GTYE4_CHANNEL_X0Y7, GTY Quad 225.
set_property PACKAGE_PIN P2 [get_ports {pcie_rxp[0]}]
set_property PACKAGE_PIN P1 [get_ports {pcie_rxn[0]}]
set_property PACKAGE_PIN R5 [get_ports {pcie_txp[0]}]
set_property PACKAGE_PIN R4 [get_ports {pcie_txn[0]}]

# PCIe lane 1, GTYE4_CHANNEL_X0Y6, GTY Quad 225.
set_property PACKAGE_PIN T2 [get_ports {pcie_rxp[1]}]
set_property PACKAGE_PIN T1 [get_ports {pcie_rxn[1]}]
set_property PACKAGE_PIN U5 [get_ports {pcie_txp[1]}]
set_property PACKAGE_PIN U4 [get_ports {pcie_txn[1]}]

# PCIe lane 2, GTYE4_CHANNEL_X0Y5, GTY Quad 225.
set_property PACKAGE_PIN V2 [get_ports {pcie_rxp[2]}]
set_property PACKAGE_PIN V1 [get_ports {pcie_rxn[2]}]
set_property PACKAGE_PIN W5 [get_ports {pcie_txp[2]}]
set_property PACKAGE_PIN W4 [get_ports {pcie_txn[2]}]

# PCIe lane 3, GTYE4_CHANNEL_X0Y4, GTY Quad 225.
set_property PACKAGE_PIN Y2  [get_ports {pcie_rxp[3]}]
set_property PACKAGE_PIN Y1  [get_ports {pcie_rxn[3]}]
set_property PACKAGE_PIN AA5 [get_ports {pcie_txp[3]}]
set_property PACKAGE_PIN AA4 [get_ports {pcie_txn[3]}]

# PCIe lane 4, GTYE4_CHANNEL_X0Y3, GTY Quad 224.
set_property PACKAGE_PIN AB2 [get_ports {pcie_rxp[4]}]
set_property PACKAGE_PIN AB1 [get_ports {pcie_rxn[4]}]
set_property PACKAGE_PIN AC5 [get_ports {pcie_txp[4]}]
set_property PACKAGE_PIN AC4 [get_ports {pcie_txn[4]}]

# PCIe lane 5, GTYE4_CHANNEL_X0Y2, GTY Quad 224.
set_property PACKAGE_PIN AD2 [get_ports {pcie_rxp[5]}]
set_property PACKAGE_PIN AD1 [get_ports {pcie_rxn[5]}]
set_property PACKAGE_PIN AD7 [get_ports {pcie_txp[5]}]
set_property PACKAGE_PIN AD6 [get_ports {pcie_txn[5]}]

# PCIe lane 6, GTYE4_CHANNEL_X0Y1, GTY Quad 224.
set_property PACKAGE_PIN AE4 [get_ports {pcie_rxp[6]}]
set_property PACKAGE_PIN AE3 [get_ports {pcie_rxn[6]}]
set_property PACKAGE_PIN AE9 [get_ports {pcie_txp[6]}]
set_property PACKAGE_PIN AE8 [get_ports {pcie_txn[6]}]

# PCIe lane 7, GTYE4_CHANNEL_X0Y0, GTY Quad 224.
set_property PACKAGE_PIN AF2 [get_ports {pcie_rxp[7]}]
set_property PACKAGE_PIN AF1 [get_ports {pcie_rxn[7]}]
set_property PACKAGE_PIN AF7 [get_ports {pcie_txp[7]}]
set_property PACKAGE_PIN AF6 [get_ports {pcie_txn[7]}]

# 主板用户 LED：Bank64，与 AD9694_SYNC1_P 保持 LVCMOS18；高电平点亮。
# MOS 栅极的外部 1.2 V 上拉不代表 Bank64 的 VCCO，不能据此选 LVCMOS12。
# LED1 / D3 显示 user_lnk_up；LED2 / D5 显示 PERST# 释放状态。
# RTL 使用开漏：灭灯驱动 0，亮灯输出 Z，由板上 4.7 kΩ 电阻拉至 1.2 V。
set_property -dict {PACKAGE_PIN AC16 IOSTANDARD LVCMOS18 DRIVE 4 SLEW SLOW} [get_ports led_pcie_link]
set_property -dict {PACKAGE_PIN AE18 IOSTANDARD LVCMOS18 DRIVE 4 SLEW SLOW} [get_ports led_pcie_reset_released]
# LED 没有外部采样时钟，仅豁免到指示灯输出的路径；不豁免内部同步级间时序。
set_false_path -to [get_ports {led_pcie_link led_pcie_reset_released}]
