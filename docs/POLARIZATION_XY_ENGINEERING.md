# 双偏振 RAW FPGA 工程

本分支从 `c0dd781` 建立，新增模式 2。原工程位于 `H7_KU5P`，独立工作树位于
`H7_KU5P_XY`，打开本目录的 `project_1.xpr`。目标器件仍为 KU5P，Vivado 2026.1。
验证范围和未完成项目以 [验证记录](../verification/POLARIZATION_XY_VALIDATION.md) 为准。

## 数据合同

X 接 CHA、Y 接 CHB。两路各 500 MS/s，14 位补码符号扩展至 16 位。
同一时间点依次保存 X、Y；每个数值小端。一个 256 位拍包含八个时间点，
低位先发生：`X0 Y0 X1 Y1 ... X7 Y7`。N 是**每路**源样点数。

| 模式 | 数据 | 每帧有效字节 | DDR 跨度 | 单路输出率 |
| --- | --- | --- | --- | --- |
| 0 | CHA 幅相，源网格四取一 | N | ceil(N/32)×32 | 125 MS/s |
| 1 | CHA RAW | 2N | ceil(2N/32)×32 | 500 MS/s |
| 2 | CHA/CHB RAW 交织 | 4N | 4N | 每路 500 MS/s |

N 为 8..251200、8 的整数倍；默认 5000。双路默认帧 20,000 字节、625 拍、
每路 10 μs。DDR 首 1 MiB 保留，数据容量 0x7ff00000 字节，完整槽数
`S=floor(0x7ff00000/stride)`，帧 k 地址 `0x00100000+(k mod S)×stride`。
默认 S=107321；环尾余量不存放完整帧。

## 软件接口

AXI-Lite `0x14=2` 选择双路；模式 0/1 的数据合同保留。复位默认仍为模式 0。
START 将完整模式/N/D 锁定，经 UI 几何计算、单一提交边沿和 ADC 握手后武装。
N、模式或 D 有任何变化，都必须 STOP 完成、事务排空且 P64=C64。
配置计算过程中到来的故障会阻止提交，不会留下部分新配置。

主机先 STOP，读取能力，再按会话协议 INIT（操作 2，非零新 ID）；配置 N/D/模式，
START 后等待 armed，然后接收 J8 触发。STOP 不清累计游标。
不能用普通 START 替代 INIT，也不能通过 INIT 清除硬故障。

| 偏移 | 读取值 |
| --- | --- |
| 0x28 | 会话协议版本 3 |
| 0x2C | 快照 28 个 32 位字 |
| 0x30 | 支持模式掩码 7 |
| 0x80..0xCC | 原 20 字位置；word1=3，word17=完整模式，word19=每路输出率 |
| 0xD0 | 通道数，双路为 2 |
| 0xD4 | 通道掩码，双路为 3 |
| 0xD8 | 编码：RAW 为 1，幅相为 2 |
| 0xDC | 布局：双路交织为 1，单路为 0 |
| 0xE0 | 每路源采样率 500000000 |
| 0xE4 | 有效载荷字节，不包含旧模式尾部补齐 |
| 0xE8 | ADC 有效位数 14 |
| 0xEC | 每存储分量位数 16 |

整份 896 位响应在 UI 域同拍冻结，再完整握手回主机。DDR CAP1 邮箱双路协议号 7，
旧幅相为 6，旧 RAW 为 5。CAP1 是诊断镜像；P64/C64 和会话以管理快照为准。
`STATUS.bit13` / `CAP1.flags.bit15` 表示 DDR 写应答错误。

仓库中的历史 Qt 主机与历史 bitstream 保留作旧版本记录；其会话版本 2 客户端
不能直接控制此版本。使用此 FPGA 必须采用支持上述版本 3、模式 2 和交织格式的主机。
交付范围为 FPGA 工程、接口规格、验证脚本和完整构建产生的配套 BIT/LTX，
实际构建结果见[整片构建记录](../verification/POLARIZATION_XY_FULL_BUILD_20261205.md)。
不包含新版 Qt 可执行文件。
V3 主机应在 ACK64 前持久化对应 RAW 数据及会话配置快照；ACK 表示这部分数据已经安全保存。

## 故障与恢复

JESD 字节错误比对应数据提前一拍，先对齐接收数据，再与两级解包并行推进。
双路模式逐源周期检查低八个字节错误，valid=1 仍会使窗口无效。
首拍错误、末拍错误与中途断供均不能发布坏帧。
错误时序依据 [AMD PG242 RX Core](https://docs.amd.com/r/en-US/pg242-jesd204c/RX-Core)。

未发写事务时主动丢弃 FIFO 残拍；请求已经发出但尚未接单时保持请求；
接单后先用真实残拍，再永久切换补零，送足已承诺拍数并等全部 B 应答。
非 OKAY B 应答立即通知当前拥有者并锁存；最后 B 错误也禁止 P 增加。
元数据和数据错误都触发全局写故障，该位不受会话 clear 清除。

INIT 在停止、源/FIFO/写链排空、消费游标和高水位握手结束、邮箱空闲后，
连续确认四拍，并在实际 clear 边沿复核硬故障。清理前失败保留旧 ID/P/C；
清理后失败保持会话无效，不发布新 ID。

仅源错误/溢出且已经 STOP 排空、无写错误/超时/邮箱故障时，可导出可信 `[C,P)`，
通过旧会话 ID ACK64；这是恢复导出，不允许继续采集。写错误、超时或邮箱故障
下 ACK64 返回结果 7，INIT 拒绝。重新采集需 FPGA 重配置或断电复位，再 INIT；
复位丢失旧会话标识和游标，DDR 残留不能作为有效新会话恢复。

## FIFO 与触发验收

保留 256×512 FIFO，开启实际读/写计数。9 位写计数与 full 共同组成 0..512
的占用观测；高水位在 ADC 域累计，经完整握手到 UI，INIT 清零。
读指针同步延迟使写域计数偏保守，不能当作同一时刻的理想队列精确占用。
新增 `u_ila_ddr4.probe3[9:0]` 为高水位、bit10 为写入器错误、bit11 为全局写错误；
原 probe0..2 编码保持。复位 full 的保护电平不计入高水位。

512 拍不是 2 GB/s 输入下的无条件吞吐承诺。预算必须计算连续忙碌期累计到达减累计服务峰值；
8 μs 停写、8 μs 以 3 GB/s 服务、再停 8 μs 的示例需要 750 拍。
FIFO 满会停止采集并禁止坏帧发布。上板需测真实水位、C2H 与 H2C 争用，
以及 N=8/16/24 时的帧/秒。未测之前不能宣称满速无损。

环满检查位于同步后的 J8 上升沿；已拒绝触发不会因 D 到期前 ACK 而重新生效。
通过准入后到实际采样才预留槽。延迟中 STOP 不预留；窗口已经开始则完成或故障排空。

## 重建与验证

完整综合、实现和配套位流导出的入口如下。脚本也支持 `synth`、`impl`、`export`
分阶段续跑；本次实际使用过程及失败重试均保存在整片构建记录中。

```powershell
E:/2026.1/Vivado/bin/vivado.bat -mode batch -log _report/xy_full.log -journal _report/xy_full.jou -source scripts/build_polarization_bitstream.tcl -tclargs all _report/polarization_xy_full/rebuild
```

以下为模块展开、数学模型与仿真入口，不能把展开检查视为完整综合或物理实现：

```powershell
E:/2026.1/Vivado/bin/vivado.bat -mode batch -source scripts/prepare_polarization_xy.tcl
E:/2026.1/Vivado/bin/vivado.bat -mode batch -source scripts/check_polarization_synthesis.tcl
E:/2026.1/Vivado/bin/vivado.bat -mode batch -source scripts/check_polarization_modules.tcl
python -X utf8 verification/polarization_xy_model.py
python -X utf8 verification/run_polarization_checks.py --output D:/vbuild/xy_sim
python -X utf8 verification/run_window_checks.py --fifo-netlist project_1.gen/sources_1/ip/fifo_256x512/fifo_256x512_sim_netlist.v --output D:/vbuild/xy_legacy
python -X utf8 verification/run_session_checks.py --fifo-netlist project_1.gen/sources_1/ip/fifo_256x512/fifo_256x512_sim_netlist.v --output D:/vbuild/xy_session
```

时序收敛、位流、板级吞吐和相干相位验收是独立阶段；3°/50 ps 等指标仍是待确认的
产品目标，不能凭数字链路仿真判为通过。当前代码不做偏振融合或相位校正。
