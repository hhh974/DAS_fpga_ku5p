# ---------------------------------------------------------------------------
# CDC_ASYNC.xdc  -  异步时钟域划分（必须以 LATE 顺序处理，等所有时钟创建完）
#
#   jesd_sys_clk  = 250 MHz，来自 LMK04828（ADC/JESD/解调域）
#   sys_clk_100m  = 100 MHz 板钟 -> clk_wiz_0 与 DDR4 MIG 的 ui_clk(333.25 MHz)
#   gth_refclk    = 250 MHz GT 参考钟
#
# 三组物理上来自不同晶振，互为异步。跨域数据走异步 FIFO（FIFO IP 自带约束），
# 控制信号走打拍同步器。不声明 clock groups 时，Vivado 会把 333<->250 当成
# 同步钟，按 1 ns 要求去卡纯异步路径（曾报 60 条 endpoint 违规，WNS -0.633 ns）。
# ---------------------------------------------------------------------------
set_clock_groups -asynchronous \
    -group [get_clocks -include_generated_clocks jesd_sys_clk] \
    -group [get_clocks -include_generated_clocks sys_clk_100m] \
    -group [get_clocks -include_generated_clocks gth_refclk]

# J8是异步事件，只豁免到第一级同步寄存器；第二级路径继续正常计时。
set_false_path -from [get_ports sync_fpga] -to [get_pins -hier -regexp {^.*/sync_pipe_adc_reg\[0\]/D$}]
