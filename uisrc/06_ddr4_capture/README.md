# CHA 可选原始 ADC / 幅相窗口采集与 PCIe Gen3 ×8

活动工程为 `D:/vivado_project/H7_KU5P/project_1.xpr`，功能分支 `feature/raw-adc-upload`，基于 `3ccc273`。ADC/JESD、正交解调和 CORDIC 始终运行；J8 的外部同步上升沿决定保存的窗口。默认保存 CHA 幅相，也可由主机选择绕过算法、直接保存 JESD 解包后的 CHA 原始样点，两者共用 FIFO、DDR4 环和 PCIe C2H 通道。

## 同步输入与窗口

- 子卡 J8 → SYNC_FPGA → FMC C22/LA18_P_CC → KU5P AC13/Bank84，顶层端口 `sync_fpga`。
- XDC 沿用本工程 Bank84 的 `LVCMOS18`。**上板接线前确认 J17 实际为 1.8 V，并确认 AWG SYNC/Marker 在板载49.9 Ω负载下的高、低电平。** 软件配置不证明硬件跳线位置，也不等于完成电气兼容验证。
- 外部脉冲高、低电平应各覆盖至少两个250 MHz采样沿；实际连接建议均至少20 ns，并由示波器确认信号质量。SYNC 必须每个待采光脉冲有一个对应上升沿。
- 输入经两级 `ASYNC_REG` 同步后判沿。若识别沿为采样周期E，延迟D的第一对样点在E+D+1；D=0也包含固定识别/控制延迟。物理边沿与采样时钟异步时存在周期量化，不能将软件延迟设置当作已校准的光路或DSP延迟。
- 窗口长度单位是**样点**。两种模式均为500 MSPS、250 MHz每拍相邻两点。幅相模式每点低16位幅度、高16位相位，四对打包为256 bit。原始模式将14位补码符号扩展到16位，八对打包为256 bit，较早样点放在低位；只采CHA，sample0/1是相邻时刻，不是两个通道。
- 原始模式的最后一拍可能只有8个有效样点，其高128位补零。窗口时间和8点对齐规则不变；补零不代表额外采样时间。
- 两种模式的触发控制延迟相同，但原始数据旁路了DSP流水线；相同延迟寄存器值不保证对应同一原始采样时刻。本版不自动补偿算法延迟，应分别标定光路/DSP时延。
- 长度范围8～251200点，必须8点对齐；默认5000点=10 µs；最大251200点=502.4 µs。主机输入µs后乘500，并检查8点对齐，显示实际生效时间。
- 触发延迟单位是**250 MHz周期（4 ns）**，默认0。无符号32位，最大约17.18秒；大延迟等待期间可以STOP取消。
- 下一次同步沿须在上个窗口结束之后到来；第一版每窗需要额外一个控制周期。推荐触发周期大于 `D*4ns + N*2ns + 4ns` 并留出异步判沿余量。

## AXI-Lite 寄存器

XDMA用户BAR对应AXI基址 `0x40000000`。已映射用户BAR的主机代码使用下列**偏移**，不要再加一次AXI基址。

| 偏移 | 名称 | 权限 | 单位/行为 | 复位值 |
|---|---|---|---|---:|
| 0x00 | START | 写命令、读0 | WSTRB[0]有效且bit0=1：锁定配置并进入武装流程 | 0 |
| 0x04 | STOP | 写命令、读0 | WSTRB[0]有效且bit0=1：停止接受新触发 | 0 |
| 0x08 | WINDOW_SAMPLES | 读写 | 8点对齐，范围8～251200 | 5000 |
| 0x0C | TRIGGER_DELAY_CYCLES | 读写 | 每单位4 ns，范围0～0xFFFFFFFF | 0 |
| 0x10 | STATUS | 只读 | 下表为独立状态位，不是累计帧游标 | — |
| 0x14 | DATA_MODE | 读写 | 0=幅度/相位，1=原始CHA；其余值非法 | 0 |

AW和W可以任意先后到达；部分字节写按WSTRB合并后验证。参数非法时返回SLVERR并保留原值。全零WSTRB对已映射可写寄存器为无操作。只读地址写入、未映射地址和未对齐地址返回SLVERR。

| STATUS位 | 含义 |
|---:|---|
| 0 | busy：从START配置开始，到STOP及全部数据排空结束均为1 |
| 1 | ready：DDR邮箱初始化完成且邮箱通道无锁存错误 |
| 2 | armed：参数已经跨域，采集端当前可接受一个新的同步沿 |
| 3 | trigger_overrun：上一窗口或触发延迟尚未结束又收到同步沿 |
| 4 | config_error：配置无法安全提交；先STOP，再纠正条件 |
| 5 | config_busy：正在配置、跨域或完成退出握手 |
| 6 | FIFO溢出 |
| 7 | 窗口内所选数据源valid缺拍 |
| 8 | FDMA写事务无进展超时 |
| 9 | 环满，未覆盖任何未读窗口 |
| 10 | 主机ACK非法 |
| 11 | ACK邮箱读超时 |
| 12 | 状态邮箱写超时 |
| 13 | 保留 |
| 14 | 最近成功提交的模式：1=原始ADC，0=幅相；STOP后保持 |
| 31:15 | 保留 |

START在busy=1或ready=0时返回SLVERR，不暂存第二次启动。参数在busy=1时写入返回SLVERR。改变窗口长度或DATA_MODE还要求所有旧帧已ACK；仅改变延迟不改变DDR布局，但同样必须等busy=0。DATA_MODE读回的是下次START的配置，STATUS.bit14是最近成功提交的模式；写模式寄存器本身不会立刻改变DDR旧数据的解释。模式、长度、延迟随START原子锁定，通过完整握手跨域后才允许armed。不要只按固定时间等待START完成，应观察armed或错误状态。

STOP发生在等待同步或延迟阶段时，取消尚未开始采样的窗口；已经开始的窗口按原长度完成，再排空FIFO/FDMA。最终等待busy=0。启动、停止均不会清除累计produced/consumed游标。

## DDR紧密环形布局

DDR总容量2 GiB，地址 `0x00000000～0x7FFFFFFF`。首1 MiB仍为既有控制邮箱预留区，数据从 `0x00100000` 开始。预留区是工程逻辑约定，不是XDMA自动产生。

每个窗口是一帧，不添加帧头，也不补齐到1 MiB；原始模式只补齐末尾的32字节DDR拍：

```text
polar_stride = WINDOW_SAMPLES * 4
raw_payload  = WINDOW_SAMPLES * 2
raw_stride   = ((raw_payload + 31) // 32) * 32
stride       = DATA_MODE == 1 ? raw_stride : polar_stride
slot_count = floor(0x7FF00000 / stride)
frame_addr = 0x00100000 + (k % slot_count) * stride
```

`k`是从复位开始累计的64位逻辑帧号。公开游标为低32位，主机必须扩展回卷；FPGA内部也扩展写游标用于再次START时的地址计算。正常运行从最后一槽回到首槽。环尾不足一帧的少量空间不使用。

默认幅相10 µs：每帧20000字节、625拍，可容纳107321帧。最大幅相502.4 µs：每帧1004800字节、31400拍。原始10 µs：5000个int16有效样点共10000字节，DDR跨度10016字节、313拍，最后16字节补零；最大原始502.4 µs：502400字节、15700拍，无尾部填充。主机按stride定位下一帧，只解析前WINDOW_SAMPLES个原始样点。

写端在真正开始采样时预留一个槽，`started-consumed < slot_count`才接收。写请求的地址和长度保持直到FDMA全部应答完成；只有正常完成的整帧才增加produced。未读帧不会被覆盖。

## 主机轮询、C2H和ACK

状态邮箱仍位于DDR `0x20`，一次C2H读取32字节，字段为小端无符号32位。**幅相窗口协议为2，原始ADC窗口协议为3**；只支持协议2的旧软件应拒绝原始模式，不能按幅相格式解码。

| 字节偏移 | 内容 |
|---:|---|
| 0x00 | magic=0x31504143（CAP1） |
| 0x04 | 协议版本：幅相=2，原始ADC=3 |
| 0x08 | 数据区起点=0x00100000 |
| 0x0C | 当前stride（每帧字节数） |
| 0x10 | 当前slot_count |
| 0x14 | 已完整写入DDR的累计帧数produced（低32位） |
| 0x18 | FPGA已接收的累计消费帧数consumed（低32位） |
| 0x1C | flags |

flags低位兼容旧布局：bit0 ready、bit1窗口正在采样、bit2采集/FIFO/FDMA未完全空闲、bit3溢出、bit4所选源缺拍、bit5写超时、bit6环满、bit7 ACK错误、bit8邮箱读超时、bit9邮箱写超时。bit10 armed、bit11 trigger_overrun、bit12 config_error、bit13 config_busy、bit14 raw_adc、bit15保留；bit16～31是START/STOP命令累计序号。版本、模式、stride和游标在同一个32字节快照中发布。

ACK邮箱仍位于DDR `0x00`，使用H2C写32字节：word0=0x314B4341（ACK1）、word1=1、word2=连续消费完成的累计帧数低32位、word3～7=0。ACK版本保持1；只有状态协议升级。ACK不得超前、回退或跨过尚未成功接收的帧。

建议主机流程：

1. 等STATUS.ready=1、busy=0，确认无硬故障；读取状态邮箱，核对magic和版本。
2. 改变窗口长度或数据模式前，先C2H读完旧帧并ACK，等待consumed追上produced及busy=0。写0x08、0x0C、0x14，可读回核对；旧幅相软件不写0x14时仍使用默认模式。
3. 写START，等待armed；外部发生器可以持续工作，FPGA只接收武装后的新上升沿。
4. 轮询DDR状态邮箱，核对本次配置对应的版本、raw_adc和stride，再按produced读取已发布帧。原始模式按小端int16解码有效的N点，跳过尾部补零；保留本次START的N快照，不能单凭对齐后的stride推断有效点数。
5. C2H可以批量读取物理连续的若干完整帧，遇环尾拆分请求。DMA块边界和trace边界不必一致，主机按帧序号和固定stride重组。
6. 数据安全进入主机自有缓冲后，再批量推进ACK；写盘线程可与C2H并行。
7. 写STOP，等待busy=0，继续读取最终produced范围内的数据，ACK后再调整窗口长度。

状态邮箱是最近一次完整发布的快照，会受当前数据写事务影响；不能把瞬间读到的旧produced视为丢帧。AXI-Lite中的ready、empty及状态位先在UI域寄存，再独立同步到主机域，因此存在数个时钟的状态延迟；这些独立标志不构成原子多位数据快照。

## 异常行为

- 窗口/延迟阶段收到额外上升沿：置overrun，完成当前窗口，禁止后续触发。主机应将本次采集标记为同步事件不完整；显式STOP/START开始新的采集段时清除该标志。
- 环满：拒绝新窗口并锁存。主机消费旧数据后仍需STOP/START，ACK不会自动恢复采集。
- valid缺拍、FIFO溢出或写超时：锁存硬故障，不发布坏帧。已承诺的FDMA事务尽量排空/补零以释放接口，但补零数据不会计入produced。恢复需要复位采集链或重新配置FPGA。
- 主机/DDR/ADC时钟和复位必须正常；本功能不承诺PCIe热复位或单域复位下保留在途采集。

## 工程与验证

活动路径：`capture_window_config`负责配置握手和紧密槽计算，`window_capture_writer`负责外部沿/窗口/组包，`fdma_frame_wr`负责写事务，`capture_ring_manager`负责邮箱和消费确认，`fdma_write_arbiter`仲裁数据与邮箱写入。旧连续采集模块保留作历史回归，不在活动XPR路径中。

配置期的除法、乘法使用迭代加减移位；采样数据路径没有运行时除法或乘法。XDC仅豁免J8到第一级同步器的异步路径。

原始模式功能开发阶段的证据见 `verification/RAW_ADC_UPLOAD_VALIDATION.md`，旧窗口证据见 `verification/WINDOW_CAPTURE_VALIDATION.md`；这两份记录描述各自阶段的验证范围。

后续 PCIe LED / SPI x4 构建已经生成包含可选原始 CHA 的新 BIT、LTX 和 BIN，实际 BIT 日期为2026-11-25，源码提交为 `3b3f295`。当前文件入口见 [发布索引](../../releases/README.md)，构建证据见 [构建记录](../../verification/PCIE_LED_SPI4_BUILD_20261124.txt)。尚无该版本的上板或 Flash 启动验证记录。此前CDC/DCI版本的bit不含原始模式功能；配置延迟默认0不代表光路/算法延迟已经标定。
