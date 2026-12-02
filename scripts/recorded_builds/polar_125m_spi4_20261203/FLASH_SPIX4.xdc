# MT25QU256ABA1EW9-0SIT，1.8 V，单颗 32 MiB，Master SPI x4。
# 配置 IO 使用器件专用引脚，不新增 RTL Flash 端口。
set_property CFGBVS GND [current_design]
set_property CONFIG_VOLTAGE 1.8 [current_design]
set_property CONFIG_MODE SPIx4 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
# KU5P 的合法档位为 31.9 MHz；板卡示例中的 50 不是该器件合法枚举值。
set_property BITSTREAM.CONFIG.CONFIGRATE 31.9 [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4 [current_design]
set_property BITSTREAM.CONFIG.SPI_FALL_EDGE YES [current_design]
