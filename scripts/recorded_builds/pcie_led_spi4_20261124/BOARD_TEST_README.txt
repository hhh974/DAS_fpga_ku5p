H7 KU5P DAS：PCIe LED / 可选原始 ADC / SPI x4 上板文件
源代码提交：3b3f295103dc2ea1babd7a6f06182456eb1cc01d
目标器件：xcku5p-ffvb676-2-i

一、同目录文件的用途
H7_DAS_pcie_led_20261124_spi4.bit：通过 JTAG 下载 FPGA。
H7_DAS_pcie_led_20261124_spi4.ltx：与上述 bit 同一次实现导出的 ILA 探针文件。
H7_DAS_pcie_led_20261124_spi4_mt25qu256.bin：SPI x4 Flash 配置镜像。
H7_DAS_pcie_led_20261124_spi4_mt25qu256.prm：镜像地址记录。
build_info.json / SHA256SUMS.txt：实际构建、时序、探针 UUID 和文件校验信息。
LTX 保留在电脑中关联调试器，不烧写到 Flash；不要与旧版 LTX 混用。

二、本版功能
默认仍为一路 CHA 幅度/相位窗口采集，J8 外部上升沿触发窗口。
窗口默认 10 us；窗口长度和延迟仍由 AXI-Lite 配置。
DATA_MODE（user BAR 偏移 0x14）：0=幅度/相位，1=原始 CHA。
模式切换须先 STOP，等写入排空并读取/ACK 所有旧帧，再设置模式并 START。
原始模式 14 位符号扩展为 16 位；10 us 有效数据 10000 字节，DDR 帧跨度 10016 字节，尾部补零。
幅相状态协议版本为 2，原始模式为 3。主机需按实际模式、协议和帧跨度解析数据。
这两个相邻 ADC 样点都属于 CHA，不能按两个采集通道解读。

三、PCIe 指示灯
LED1 / D3 / AC16：user_lnk_up，亮表示 PCIe 链路建立。
LED2 / D5 / AE18：PERST#，亮表示主机复位释放。
两路用独立板载 100 MHz 时钟两级同步，不依赖 J8 脉冲。
LED 使用 LVCMOS18 开漏，灭灯拉低、亮灯高阻，由原有 1.2 V / 4.7 kΩ 上拉点亮。

确认新程序已配置、板载时钟正常后：
- LED2 亮、LED1 灭：复位已释放，但 PCIe 链路尚未建立。
- 两灯亮：链路已建立，仍需设备管理器和驱动确认主机枚举/软件状态。
- 两灯灭：观察到复位和 link 均低；程序未配置或板载时钟异常也会影响判断。
LED 显示当前状态，不锁存瞬间掉链或复位事件；这版没有新增 PCIe LTSSM ILA。

四、建议的 JTAG 首轮测试
1. Hardware Manager 选择本版 bit 和同名 ltx，下载后刷新设备。
2. 保持板卡供电，再重启主机；分别记录 J8 无脉冲和有脉冲时两个 LED 的状态。
3. 查看设备管理器中的当前设备，核对 PCI\VEN_10EE&DEV_9038；未知设备/黄色感叹号也要记录。
4. 保持 SMA 接线相同，仅改变 AWG 输出开/关，可区分接线条件和实际脉冲的影响。
5. PCIe 建链和驱动正常后，先读 AXI-Lite 寄存器，再 START、输入 J8 脉冲，最后测试一帧 C2H。
本次新增 LED 只提供定位信息，不能据此认定此前“有 J8 脉冲才识别”的原因已经修复。

五、ILA 最基本的 DDR 观察
使用 u_ila_ddr4：先立即采样，确认 probe0[11]=ddr4_calib、probe0[10]=ui_rstn 为 1。
配置窗口并 START 后，用 probe0[5]=fdma_wareq 的上升沿触发，再输入 J8 脉冲。
检查 probe0[4]=fdma_wvalid 与 probe0[3]=fdma_wready 的握手，probe0[2]=fdma_wbusy，
并观察 probe2[31:0] 的完成帧计数是否递增。
若无触发，依次检查主机 START、capture ready、J8 电平/边沿、窗口控制和 DDR 校准。
ADC/JESD/解调的原有观测保留在 ila_data；具体探针以配套 LTX 为准。

六、SPI x4 固化参数
板载 Flash：MT25QU256ABA1EW9-0SIT，256 Mbit / 32 MiB、1.8 V。
Vivado Configuration Memory：mt25qu256-spi-x1_x2_x4，单颗。
镜像接口：SPIx4；加载地址：0x00000000。
bitstream 配置：CONFIG_MODE=SPIx4，SPI_BUSWIDTH=4，CONFIGRATE=31.9 MHz，
SPI_FALL_EDGE=YES，COMPRESS=TRUE，CONFIG_VOLTAGE=1.8，CFGBVS=GND。
SPI 位宽是 Flash 配置总线，与 PCIe Gen3 x8 lane 数无关。

Hardware Manager → Add Configuration Memory Device，选择上述器件。
Program Configuration Memory Device 中选择本版 BIN 和配套 PRM，
Address Range 使用 Configuration File Only，执行 Erase、Program、Verify。
该操作会替换镜像覆盖区域的已有启动内容。
烧写验证通过后，按本板手册将启动模式设为 Master SPI，再进行断电上电启动测试。
自动启动后观察 ILA 仍需关联本版 LTX。

七、验证边界
实际实现的时序/CDC/DRC、源文件校验和 BIN 逐字节核对结果记录在 build_info.json。
SYSREF 相对 JESD 时钟的板端相位/输入延迟仍待测；ADC SYNC 外部输出时序仍待确认。
这些待确认项沿用上一版的已记录边界，没有填入虚假测量值或扩大 false path 来消除报告。
严格通用 RTL 风格门禁未全部通过，与实际 Vivado 实现验证分开记录。
本次生成不包含硬件下载、PCIe 枚举、DMA 传输、Flash 烧写或掉电启动的实测结果。
