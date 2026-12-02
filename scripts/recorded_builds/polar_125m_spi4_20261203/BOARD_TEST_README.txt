H7 KU5P：125 MS/s幅相 / 会话接口2 / SPI x4 上板包
任务开始日期：2026-12-02；复位修复重建：2026-12-03；计划上板日期：2026-12-03
功能源码提交：523d4a55e02a121b204a8dfc6e5a4a32efb590f9；基线：f16161bb5921b5997640b706053f084d0b85b04c
目标器件：xcku5p-ffvb676-2-i；Vivado 2026.1

一、配套文件
H7_DAS_125M_20261203_spi4.bit：JTAG下载文件。
H7_DAS_125M_20261203_spi4.ltx：同一份最终布线设计导出的ILA探针。
H7_DAS_125M_20261203_spi4_mt25qu256.bin：SPI x4 Flash镜像。
H7_DAS_125M_20261203_spi4_mt25qu256.prm：镜像地址记录。
build_info.json / SHA256SUMS.txt：实际实现结果、探针UUID和文件校验值。
host_capture_control/capture_control.exe：配套的新Qt上位机及运行库。
保留host_capture_control整个目录。需要Windows x64和已安装的XDMA驱动。
LTX留在电脑上关联Hardware Manager，不烧入Flash；各文件不得与旧版混用。

二、先完成JTAG和低速单窗验证
1. 用本包BIT与同名LTX下载。确认FPGA配置完成，关联本版探针。
2. 检查PCIe：LED2/PERST释放，LED1/link建立；再核对设备枚举和XDMA驱动。
   若主机未枚举，保持板卡程序已加载再重启主机，并记录有/无J8脉冲时的现象。
   LED只提供状态观察，不能据此宣称此前枚举问题已被修复。
3. u_ila_ddr4立即采样：probe0[11]=ddr4_calib、probe0[10]=ui_rstn应为1。
   ila_data保留原始ADC、I/Q和幅相观测。两核时钟分别为ADC域和DDR UI域。
   ila_data的probe0～7实际宽度为14位；I/Q及幅相为16位，查看原始ADC时按14位有符号数解释。
   幅相采集前确认ila_data的probe12(I/Q valid)、probe17(polar valid)连续有效。
   该ILA仍观察全速DSP；四取一发生在DDR窗口组包处，不能以ILA全速输出判断抽取失效。
4. 启动本包上位机；首次可将接收缓冲从默认4096MiB改成256MiB，DMA上限4/8MiB均可。
   默认幅相、源窗口5000点、延迟0。未建立会话时软件自动执行安全INIT。
   “开始采集”后需等待J8外部上升沿，START本身不产生数据窗口。
5. 首轮用约1kHz的J8脉冲，先采少量窗口。检查输出JSON、文件字节数及完整帧数。
   J8高低电平均建议至少20ns；接线前确认Bank84/J17为1.8V，且信号源在板载49.9欧姆负载下的电平兼容。
6. 点击停止后等待窗口及DMA/写盘全部完成。START/STOP不清零累计帧数。
   改模式或窗口长度前，必须STOP并消费/ACK所有旧帧；INIT不得用来丢弃未读帧。

三、实际布局与10km设置
WINDOW_SAMPLES一直以500 MS/s源点计时，每源点2ns；延迟每单位4ns。
幅相每个窗口保留源索引0、4、8……，输出125 MS/s，每点8ns；原始CHA保持500 MS/s。
幅相每点低16位幅度、高16位相位，时间较早点在低位；RAW为14位补码符号扩展至int16。

模式       源窗口点数  窗口时长  输出点数  文件有效字节  DDR槽字节  尾填充
幅相       5000        10us      1250      5000          5024       24
幅相       50000       100us     12500     50000         50016      16
原始CHA    5000        10us      5000      10000         10016      16
原始CHA    50000       100us     50000     100000        100000     0

按光纤中传播速度约2e8m/s、后向散射往返计算，10km约100us，源窗口可从50000点开始验证。
500 MS/s对应约0.2m采样点间隔，125 MS/s对应约0.8m；不等同于实际空间分辨率。
每帧是独立触发窗口，帧间间隔由J8决定，不能把不同帧拼成无间隙的125 MS/s连续波形。
同一光纤位置的振动采样率由触发重复率决定；0.8m描述的是沿光纤方向的距离栅格。
保持100us窗口时，触发周期必须大于“延迟*4ns + 100us + 4ns”，并留异步判沿余量；
首轮仍建议1kHz，确认稳定后再提高频率，不能直接使用100us的无余量触发周期。
默认窗口仍为5000点/10us，没有自动改为10km。
在50000源点、1kHz触发时，幅相有效数据约50MB/s、每分钟3GB；RAW约100MB/s、每分钟6GB。
以上是数据量计算，不是本机实盘吞吐测试；先短时确认帧数/文件大小，再提高触发率或延长采集。

四、协议与故障定位
幅相CAP1版本6，RAW版本5；会话快照接口版本2。旧BIT和旧主机不能用于本次验证。
AXI-Lite 0x20能力标识为0x31534553。按会话协议发快照命令后，0x84应为2；
0xCC应为幅相125000000或RAW500000000。0xCC是冻结快照的一部分，不能当作实时独立寄存器拼接读取。
新主机验证速率与模式，按stride定位下一帧，写盘去掉尾填充。数据文件不含DDR补零字节。
关注STATUS的trigger_overrun、FIFO溢出、源valid缺拍、FDMA超时和环满；不要清掉标志后继续认作正常采集。
u_ila_ddr4：probe0[5]=fdma_wareq，bit4=wvalid，bit3=wready，bit2=wbusy；
probe1[47:16]=fdma_waddr、[15:0]=fdma_wsize；probe2[31:0]=已完成帧计数。
正常发布必须等整帧写完。STOP在延迟期取消窗口，在已开始采样时完成原窗口再排空。

五、SPI x4固化
Flash：MT25QU256ABA1EW9-0SIT，256Mbit/32MiB，1.8V。
Configuration Memory器件：mt25qu256-spi-x1_x2_x4，单颗Flash。
镜像接口SPIx4，起始地址0x00000000；CONFIGRATE=31.9MHz，SPI_BUSWIDTH=4，
SPI_FALL_EDGE=YES，COMPRESS=TRUE，CONFIG_VOLTAGE=1.8，CFGBVS=GND。
先确认JTAG功能正常，再在Hardware Manager选择本包BIN与同名PRM。
Address Range选择Configuration File Only，执行Erase、Program、Verify。
这会替换镜像覆盖区域的已有Flash内容。成功后按本板手册设置Master SPI启动模式，
再断电上电检查DONE、PCIe、DDR和采集。未确认本板启动拨码图，不指定开关编号或方向。

六、检查结果及剩余边界
最终布局布线、时序、DRC、CDC、总线偏斜和探针UUID结果见build_info.json。
正式时序WNS为+0.100ns，WHS为+0.002ns；最小hold位于ILA内部，裕量较小。WPWS为0对应PCIe硬核的额定最小周期检查，失败端点为0。
已有降采样/会话13个xsim场景、Qt52项回归及Release构建通过；本次补充7组基础回归，
另补50000源点的几何与真实FIFO数据集成验证。
上述9项覆盖未改动模块；本次复位修复后另外3项仿真通过，包含27项复位边界检查和真实FIFO会话集成。
发现的INIT/FIFO复位CDC-10已通过ADC域单一复位输出寄存器修复；基础复位仍异步断言，释放和INIT响应增加一个ADC周期。
真实FIFO对比检查从1项Critical变为0，最终完整工程CDC结果另见build_info.json。正常采样数据流水线及物理时钟未改。
当前I/Q FIR为334抽头，按实际量化系数计算，62.5MHz以上最大响应约-75.7dB（相对直流）。
其相对直流的首次-3dB频率约11.34MHz；输出125 MS/s并不意味着有效基带带宽达到62.5MHz。
该值是线性FIR数值结果，不是光学实测，也不代表幅相非线性变换后的全部信号质量已验证。
FIR理论群延迟333ns；整条DSP流水线、异步触发和光路还带来其他延迟，距离零点须实际标定。
J8仍在250MHz域按4ns时间网格判沿，未增加亚采样时间戳；跨帧同一距离点的对齐也要实测。
RAW旁路DSP，因此相同触发延迟设置不能直接当作两种模式逐点时间对齐。
SYSREF板端相位/输入延迟、ADC SYNC外部输出时序仍待实测，SPI板级偏差使用既有设计预算。
DDR RESET_n由MIG管理，没有通用输出延迟约束；其上电复位顺序和DDR校准仍需在板上确认。
原生严格RTL风格门禁未全部通过，与实际Vivado构建结果分开记录。
本包生成过程未下载硬件，未实测枚举、DDR、DMA、光学性能、Flash烧写或掉电启动。
