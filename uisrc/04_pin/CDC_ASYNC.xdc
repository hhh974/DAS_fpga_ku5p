# ---------------------------------------------------------------------------
# CDC_ASYNC.xdc  -  跨域约束（必须以 LATE 顺序处理，等所有时钟创建完）
#
#   jesd_sys_clk  = 250 MHz，来自 LMK04828（ADC/JESD/解调域）
#   sys_clk_100m  = 100 MHz 板钟 -> clk_wiz_0 与 DDR4 MIG 的 ui_clk(333.25 MHz)
#   gth_refclk    = 250 MHz GT 参考钟
#
# 板载晶振与 LMK 域异步；跨域数据走 FIFO/XPM，控制信号使用同步器。
# 不在 JESD 与板钟之间使用 set_clock_groups，否则会覆盖 FIFO/XPM 自带的
# set_max_delay -datapath_only。通用 4 ns 预算约束实际布线，忽略无意义的时钟相位；
# IP 内部更具体的 pin/cell 约束仍按 Vivado 优先级生效。
# ---------------------------------------------------------------------------
set adc_domain_clocks   [get_clocks -include_generated_clocks jesd_sys_clk]
set board_domain_clocks [get_clocks -include_generated_clocks sys_clk_100m]
set gt_domain_clocks    [get_clocks -include_generated_clocks gth_refclk]
set_max_delay -datapath_only 4.000 -from $adc_domain_clocks -to $board_domain_clocks
set_max_delay -datapath_only 4.000 -from $board_domain_clocks -to $adc_domain_clocks

# GT 参考时钟域沿用原来的隔离；ADC 与 DDR 两组不再相互切断。
set_clock_groups -asynchronous -group $gt_domain_clocks \
    -group [get_clocks -include_generated_clocks {jesd_sys_clk sys_clk_100m}]

# 频率计使用源域寄存 Gray 码。限制首级同步器前的路径和位间偏斜，
# 后两级同步器的同域 setup/hold 检查保持有效。
set freq_gray_source [get_cells -quiet -hier -regexp {^u_freqm/gray_t_reg\[[0-9]+\]$}]
set freq_gray_first  [get_cells -quiet -hier -regexp {^u_freqm/g1_reg\[[0-9]+\]$}]
set_max_delay -datapath_only 4.000 -from $freq_gray_source -to $freq_gray_first
set_bus_skew  3.000 -from $freq_gray_source -to $freq_gray_first

# DCI LOCKED 为原语产生的异步状态，只豁免到启动模块同步器的第一级。
set_false_path -to [get_pins {u_ddr_dci_startup/locked_sync_reg[0]/D}]

# J8是异步事件，只豁免到第一级同步寄存器；第二级路径继续正常计时。
set_false_path -from [get_ports sync_fpga] -to [get_pins -hier -regexp {^.*/sync_pipe_adc_reg\[0\]/D$}]

# XDMA 链路状态异步进入板载 100 MHz 观察域，仅豁免第一级同步器的 D 输入。
# PERST# 首级沿用 PCIE_PIN.xdc 的外部异步复位例外；两路第二级继续正常计时。
set_false_path -to [get_pins {pcie_link_led_sync_reg[0]/D}]
