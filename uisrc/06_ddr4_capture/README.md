# CHA 可选原始 ADC / 幅相窗口采集与 PCIe Gen3 ×8

本工作树已增加双偏振 RAW 模式 2、会话接口 3 和故障恢复保护。
新增/变更合同以 [双偏振工程说明](../../docs/POLARIZATION_XY_ENGINEERING.md) 为准：
`N/mode/D` 均要求停止排空并消费旧帧；896 位快照覆盖 0x80..0xEC；
原始双路为 `X0 Y0 X1 Y1 ...`。下文保留单路模式的原有详细时序合同。

当前分支为 `codex/polarization-diversity-raw-xy`，独立工程为 `D:/vivado_project/H7_KU5P_XY/project_1.xpr`。以下单路详细合同源于 `feature/raw-adc-upload` 及其后续会话扩展；ADC/JESD、正交解调和 CORDIC 始终运行，J8 的外部同步上升沿决定保存的窗口。双路新增合同见上方链接。

历史 [2026-12-02 会话协议](../../docs/SESSION_PROTOCOL_20261202.md) 增加完整 P64/C64、冻结快照、独立 INIT、带会话 ID 的 ACK。START/STOP 保持累计，旧 DDR ACK 不再消费。本分支将其快照扩至接口 3、0x80～0xEC，单路 CAP1 协议 6/5 保留，双路为 7。

## 同步输入与窗口

- 子卡 J8 → SYNC_FPGA → FMC C22/LA18_P_CC → KU5P AC13/Bank84，顶层端口 `sync_fpga`。
- XDC 沿用本工程 Bank84 的 `LVCMOS18`。**上板接线前确认 J17 实际为 1.8 V，并确认 AWG SYNC/Marker 在板载49.9 Ω负载下的高、低电平。** 软件配置不证明硬件跳线位置，也不等于完成电气兼容验证。
- 外部脉冲高、低电平应各覆盖至少两个250 MHz采样沿；实际连接建议均至少20 ns，并由示波器确认信号质量。SYNC 必须每个待采光脉冲有一个对应上升沿。
- 输入经两级 `ASYNC_REG` 同步后判沿。若识别沿为采样周期E，延迟D的第一对样点在E+D+1；D=0也包含固定识别/控制延迟。物理边沿与采样时钟异步时存在周期量化，不能将软件延迟设置当作已校准的光路或DSP延迟。
- 窗口长度单位是**500 MSPS源样点（2 ns）**。输入保持500 MSPS、250 MHz每拍相邻两点。WINDOW_SAMPLES始终按输入时间网格计数；幅相在每个窗口内保留索引0、4、8等样点，输出125 MSPS、每点间隔8 ns，有效输出N/4点。幅相每点低16位幅度、高16位相位，每8个输出点打包为256 bit。原始模式将14位补码符号扩展到16位，八对打包为256 bit，较早样点放在低位；只采CHA，sample0/1是相邻时刻，不是两个通道。
- 幅相末拍可能只有2、4或6个有效点，原始末拍可能只有8个有效点；有效点位于低位，其余高位补零。窗口时间和8个源点对齐规则不变；补零不代表额外采样时间。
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

每个窗口是一帧，不添加帧头，也不补齐到1 MiB；两种模式都补齐末尾的32字节DDR拍：

```text
polar_samples = WINDOW_SAMPLES // 4
polar_payload = polar_samples * 4
polar_stride = ((polar_payload + 31) // 32) * 32
raw_payload  = WINDOW_SAMPLES * 2
raw_stride   = ((raw_payload + 31) // 32) * 32
stride       = DATA_MODE == 1 ? raw_stride : polar_stride
slot_count = floor(0x7FF00000 / stride)
frame_addr = 0x00100000 + (k % slot_count) * stride
```

`k`是当前会话内累计的64位逻辑帧号。主机使用会话快照的P64/C64；低32位邮箱仅供诊断。FPGA使用完整游标确定再次START的地址。正常运行从最后一槽回到首槽。环尾不足一帧的少量空间不使用。

默认幅相10 µs：1250个有效点、5000有效字节，DDR槽5024字节、157拍，末拍24字节补零，可容纳427236帧。最大幅相502.4 µs：62800点、251200字节、7850拍，无尾填充。原始10 µs：5000个int16有效样点共10000字节，DDR跨度10016字节、313拍，最后16字节补零；最大原始502.4 µs：502400字节、15700拍，无尾部填充。主机按stride定位下一帧，只保存有效payload；幅相N/4点，RAW为N点。文件元数据记录sourceSampleRateHz、sampleRateHz、decimationFactor及outputSamples。

写端在真正开始采样时预留一个槽，`started-consumed < slot_count`才接收。写请求的地址和长度保持直到FDMA全部应答完成；只有正常完成的整帧才增加produced。未读帧不会被覆盖。

## 主机状态与消费确认

通过会话接口请求一致快照，读取 P64、C64、会话 ID、有效位与布局。上位机按完整帧定位与组批 C2H；完整成功并转交独占主机缓冲后，通过 AXI-Lite 提交当前会话的累计 ACK64。状态及消费接口的字段、错误码、INIT 条件和时序见会话协议。

DDR 0x20 仍发布 CAP1 诊断状态，布局保留、版本为幅相6/原始5；其中 P/C 低位不可用于新进程完整位置恢复。DDR 0x00 ACK 轮询在活动 SESSION_MODE 中关闭，写入旧 ACK 不再生效。数据区起点和每点字段保持不变；幅相125 MS/s，帧布局按上述四倍抽取公式。

STOP 后继续读完最终完整帧并 ACK，再等待写盘。INIT 还要求停止和排空，拒绝丢弃未读帧；正常 START 不自动清零。触发重叠、环满等行为保持；硬故障恢复不由安全 INIT 强制绕过。

## 工程与验证

活动路径：`capture_window_config`负责配置握手和紧密槽计算，`window_capture_writer`负责外部沿/窗口/组包，`fdma_frame_wr`负责写事务，`capture_ring_manager`负责邮箱和消费确认，`fdma_write_arbiter`仲裁数据与邮箱写入。旧连续采集模块保留作历史回归，不在活动XPR路径中。

配置期的除法、乘法使用迭代加减移位；采样数据路径没有运行时除法或乘法。XDC仅豁免J8到第一级同步器的异步路径。

原始模式功能开发阶段的证据见 `verification/RAW_ADC_UPLOAD_VALIDATION.md`，旧窗口证据见 `verification/WINDOW_CAPTURE_VALIDATION.md`；这两份记录描述各自阶段的验证范围。

当前125 MS/s幅相修改的证据见 [四倍抽取验证记录](../../verification/POLAR_DECIMATION_VALIDATION_20261202.md)。本次保留FIR、CORDIC及所有物理时钟和XDC，在窗口组包处抽取。配套 [SPIx4发布](../../releases/polar_125m_spi4_20261203/README.md)已生成并通过完整实现和文件校验，尚未上板。上板前检查还修复了INIT/FIFO复位CDC：新增capture_adc_reset由ADC域单一寄存器驱动，基础复位异步拉低，释放和INIT响应在ADC边沿更新；会话仍等待清理握手及ready，正常数据流水线不变。见 [构建记录](../../verification/POLAR_125M_SPI4_BUILD_20261203.md)。

历史 PCIe LED / SPI x4 构建曾生成可选原始 CHA 的 BIT、LTX 和 BIN（不含新会话和抽取功能），实际 BIT 日期为2026-11-25，源码提交为 `3b3f295`。当前文件入口见 [发布索引](../../releases/README.md)，构建证据见 [构建记录](../../verification/PCIE_LED_SPI4_BUILD_20261124.txt)。尚无该版本的上板或 Flash 启动验证记录。此前CDC/DCI版本的bit不含原始模式功能；配置延迟默认0不代表光路/算法延迟已经标定。
