# 外部 SPI 时序：仅用于 implementation，LATE 顺序。
# Clocking Wizard 的完整时钟在 IP OOC 网表合并后才可传播到 SPI 寄存器。
# 两个配置 SPI 都是 100 MHz 控制、10 MHz SCLK、CPOL=0/CPHA=0。
# RTL 在 SCLK 下降沿移位，首位预装；仿真必须确认数据建立/保持均至少 50 ns。
# 这里只对 SPI 输出数据和片选设置使能多周期，不影响配置控制器内部路径。
# setup=5*10ns；hold=8 将原 40ns hold 关系移到 -40ns，保守使用 40ns 保持窗口。
# 外部预算：板上数据/片选相对 SCLK 的走线偏差不超过 +/-5ns（设计预算，非实测值）。
# YXW9694: data setup/hold=4/2ns, CS setup/hold=2/2ns。
# LMK04828: data setup/hold=10/10ns, CS setup/hold=10/30ns。
# XDC 仅放约束命令；端点个数、源时钟周期和有效边沿关系由构建 Tcl 检查。
create_generated_clock -name adc_spi_sclk \
    -source [get_pins ui_ad9694_config/ui_spi_tx_inst/spi_clk_reg/C] \
    -divide_by 10 [get_ports AD9694_SPI_SCLK]
set_output_delay -clock adc_spi_sclk -max  9.000 [get_ports AD9694_SPI_SDIO]
set_output_delay -clock adc_spi_sclk -min -7.000 [get_ports AD9694_SPI_SDIO]
set_output_delay -clock adc_spi_sclk -max  7.000 [get_ports AD9694_SPI_CS]
set_output_delay -clock adc_spi_sclk -min -7.000 [get_ports AD9694_SPI_CS]
set_multicycle_path 5 -setup -start \
    -from [get_clocks -of_objects [get_pins ui_ad9694_config/ui_spi_tx_inst/spi_clk_reg/C]] \
    -to [get_ports {AD9694_SPI_SDIO AD9694_SPI_CS}]
set_multicycle_path 8 -hold -start \
    -from [get_clocks -of_objects [get_pins ui_ad9694_config/ui_spi_tx_inst/spi_clk_reg/C]] \
    -to [get_ports {AD9694_SPI_SDIO AD9694_SPI_CS}]

create_generated_clock -name lmk_spi_sclk \
    -source [get_pins ui_lmk04828_config/ui_spi_tx_inst/spi_clk_reg/C] \
    -divide_by 10 [get_ports LMK04828_SPI_CLK]
set_output_delay -clock lmk_spi_sclk -max  15.000 [get_ports LMK04828_SPI_SDIO]
set_output_delay -clock lmk_spi_sclk -min -15.000 [get_ports LMK04828_SPI_SDIO]
set_output_delay -clock lmk_spi_sclk -max  15.000 [get_ports LMK04828_SPI_CS]
set_output_delay -clock lmk_spi_sclk -min -35.000 [get_ports LMK04828_SPI_CS]
set_multicycle_path 5 -setup -start \
    -from [get_clocks -of_objects [get_pins ui_lmk04828_config/ui_spi_tx_inst/spi_clk_reg/C]] \
    -to [get_ports {LMK04828_SPI_SDIO LMK04828_SPI_CS}]
set_multicycle_path 8 -hold -start \
    -from [get_clocks -of_objects [get_pins ui_lmk04828_config/ui_spi_tx_inst/spi_clk_reg/C]] \
    -to [get_ports {LMK04828_SPI_SDIO LMK04828_SPI_CS}]

# LMK RESET 是持续电平型异步复位，脉宽由初始化状态机保证，不是时钟采样数据。
set_false_path -to [get_ports LMK04828_SPI_RESET]

# SYSREF 仍需 FPGA 引脚处相对 JESD 时钟的实测到达时间，不伪造输入延迟。
# AD9694_SYNC1/2 的外部接口时序单独评审，不能与 J8 异步触发一并豁免。
