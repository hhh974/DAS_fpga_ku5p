# 125 MS/s 幅相窗口修改与验证

日期：2026-12-02。活动工程：`D:/vivado_project/H7_KU5P/project_1.xpr`。
修改前提交：`46fdb76a73ebcd141ac695ee7113a014f19ae703`。
本次按用户确认的“125 MS/s、保持窗口时长、减少输出点数”实施。

## 实际行为

- FIR、CORDIC、ADC/JESD、250 MHz 采集时钟、UI/PCIe 时钟及 XDC 保持原样。未新增时钟域，也未将数据有效率当作物理时钟修改约束。
- `window_capture_writer` 在每个幅相窗口内选择源索引 0、4、8……；相邻输出点间隔 8 ns。每次新窗口重新确定抽取相位。
- `WINDOW_SAMPLES=N` 仍表示 500 MS/s 源网格上的时间，采集仍持续 N/2 个 250 MHz 周期；范围与对齐仍为 8..251200、8 的倍数，延迟单位仍为 4 ns。
- 幅相有效点数 N/4，每点低 16 位幅度、高 16 位相位，较早样点在低位。payload=N 字节，DDR stride=ceil(N/32)*32。末拍可含 2/4/6 个有效点，其余补零。
- RAW CHA 保持 500 MS/s、N 个 int16 样点、payload=2N；符号扩展、相邻点顺序及尾拍补零保持原行为。
- 每个源周期仍检查 valid，包括未保留的周期。幅相最后一拍等待最后源周期通过有效性检查后才提交；该周期缺拍不得发布坏帧。
- START/STOP/INIT、累计游标、外部触发、原同步复位、`u_fifo`/`u_writer` 层次和 FDMA 应答合同保持。抽取改变输出数据量，不改变 FIR 频响，也不减少 FIR/CORDIC 资源。

默认 N=5000：窗口仍为 10 us；幅相输出 1250 点、5000 有效字节、5024 槽字节、157 个 256-bit 拍、427236 个环槽。RAW 为 5000 点、10000 有效字节、10016 槽字节。

## 配套协议与主机

幅相 CAP1 协议改为 6，活动 RAW 仍为 5。会话快照 word1 改为接口 2，word19/0xCC 同拍发布输出采样率（幅相 125000000、RAW 500000000 Hz）；word12 继续表示源窗口 N。

Qt 客户端拒绝旧会话接口及模式/采样率矛盾的快照，按新 stride 组批、按有效 payload 去尾填充。JSON 新增源采样率、输出采样率、抽取倍数、输出点数及窗口点数语义；界面同时显示窗口时长、输出点数和输出速率。

仓库 `host/H7_CaptureControl` 与实际开发目录 `D:/vivado_project/H7_CaptureControl` 同步维护。旧发布 BIT 和历史 Word 1.1 不包含此行为，不能配套使用；当前文字协议见 `docs/SESSION_PROTOCOL_20261202.md`。

## 备份与证据位置

修改先在 `_report/d4/stage` 完成，再经过验证和 SHA-256 核对提升到活动源码。原始文件备份在 `_report/d4/prechange.zip`，基线哈希在 `baseline_hashes.json`；提升清单及外部 Qt 备份在同一证据目录。报告、仿真缓存、DCP、Qt 构建产物未纳入 Git。

真实 FIFO 仿真网表来自 `D:/vbuild/H7_20261124_led/project_1.gen/sources_1/ip/fifo_256x512/fifo_256x512_sim_netlist.v`。当前 XPR 实际引用 `project_1.srcs/sources_1/ip/fifo_256x512_1/fifo_256x512.xci`；与该构建的对应活动 XCI 逐字节相同，SHA-256 为：

```text
548d21697d35fbf99d42a4e22a9f3796cfc895cb74231cffc92788add4dbf405
```

## 独立功能验证

| 检查 | 实际结果与范围 |
| --- | --- |
| `run_window_checks.py --suite window` | 10 个 xsim 模式全部通过；真实 FIFO/XPM，逐拍数据、0/8/16/24 字节尾填充、RAW 回归、模式 CDC、STOP、环满、ACK、回卷、缺拍、FIFO 溢出、FDMA 超时及在途排空。模式9专门覆盖最后被丢弃的幅相源周期缺拍。正常模式完成20帧、63598拍比较。 |
| `run_session_checks.py` | 2 个 xsim 场景通过：控制器一致快照/采样率/ACK/超时；真实 FIFO 的会话窗口集成、INIT 保护、模式切换、地址、旧会话 ACK 拒绝。 |
| `tb_window_config` | 1 个 xsim 场景通过，含15组几何配置；以独立64位算术校验布局、最大延迟与32位累计游标回卷。 |
| `window_capture_model.py` | 通过：源窗口时间不变、四取一索引、帧/槽长度、最大窗口及环地址数学模型。 |
| `verify_axi_lite_reg.py` | 通过：寄存器及相关静态合同。 |
| Qt `tests/run-tests.ps1` | 52 项通过、0 失败；模拟 DMA、真实临时文件写盘，覆盖所有幅相尾填充、跨槽/跨批、元数据、旧接口拒绝、错误速率拒绝以及 RAW 回归；未访问 XDMA 设备。 |
| Qt `build.ps1` | MSVC/Qt 6.8.3 Release 构建通过；生成 `capture_control.exe`。检查了测试生成的 RAW 界面截图。 |

合计13个 xsim 场景，不将静态检查算作仿真。独立黄金数据从外部触发时刻计算源索引，再选择每第四点；没有从 DUT 的抽取计数器推导期望值。

本机命令与输出：

```powershell
# 下列命令在 _report/d4/stage 根目录运行；使用匹配的真实 FIFO 网表。
python verification/run_window_checks.py --fifo-netlist D:/vbuild/H7_20261124_led/project_1.gen/sources_1/ip/fifo_256x512/fifo_256x512_sim_netlist.v --output D:/vivado_project/H7_KU5P/_report/d4/ws --suite window
python verification/run_session_checks.py --root D:/vivado_project/H7_KU5P/_report/d4/stage --fifo-netlist D:/vbuild/H7_20261124_led/project_1.gen/sources_1/ip/fifo_256x512/fifo_256x512_sim_netlist.v --output D:/vivado_project/H7_KU5P/_report/d4/ss
& host/H7_CaptureControl/tests/run-tests.ps1
& host/H7_CaptureControl/build.ps1
```

`tb_window_config` 使用同一窗口 runner 的 `run()`，单独执行 xvlog、xelab `--standalone` 和 axsim；证据为 `_report/d4/config_sim/{compile,elaborate,simulate}.log`。其余仿真逐项日志在 `ws`、`ss`，Qt 证据为 `qt_regression.log` 与 `qt_release.log`。

沙箱内 xelab 的生成 C 编译曾失败（43-3409），同一命令经自动审批在沙箱外运行成功；该失败与后续通过日志均保留。不将失败尝试隐藏为首次成功。

## 综合检查边界

Vivado 2026.1 完成全部顶层 RTL elaboration（含 BD wrapper、ILA 接口）；此步骤使用厂商纯接口声明，只能证明 RTL 连接展开。`capture_session_control` 局部 OOC 综合完成，报告在 `session_*`。

首次窗口 OOC 综合完成但 FIFO 为黑盒，产生 Project 1-486 critical warning；直接导入旧 IP DCP 的补充尝试失败（Project 1-9）。保留 `vivado_synth.log`、`link_fifo.log`，不把这两次操作称为完整 IP 链接成功。

随后直接读取 `ip/fifo_256x512` 下同名 XCI 的尝试也失败：该副本的 `gen_directory/OUTPUTDIR` 指向旧 `ddr4_test.gen`，无法找到 IP 模块（Synth 8-439，`synth_window_ip.log`）。核对当前 XPR 后改用其实际引用的 `ip/fifo_256x512_1`。两份 XCI 的功能参数相同，差异为输出目录及校验字段；没有修改活动 XCI 或更换 FIFO 逻辑。

最终以活动 XCI 执行 `synth_window_active_ip.tcl`，窗口模块 OOC 综合与真实 FIFO DCP 自动链接通过：0 errors、0 critical warnings，102条普通警告；未解析黑盒为0。日志为 `synth_window_active_ip.log`，报告为 `window_ip_*`。普通警告包括四倍抽取后不再消费 mag1/ph1、既有未使用端口、case equality 的综合替换及 IP 路径提示；不把此结果表述为零警告。

该局部脚本只建立两路端口时钟并加载 IP 自带约束，没有加载全部顶层系统约束。局部时序报告为 WNS=-0.302 ns、TNS=-2.575 ns，9个不满足端点均在 ADC/UI 跨域首级同步路径；单时钟域 WNS 分别为 +2.110 ns（ADC）和 +1.310 ns（UI）。这些数字是未布局布线、系统约束不完整的估算，不能称为时序通过。局部 CDC 报告仅列15项 CDC-3 信息；未约束输入端口被跳过，也不能作为全工程 CDC 签核。

以上不是完整工程实现：未进行全工程综合/布局布线及完整时序收敛，未生成新 BIT/BIN/LTX，未进行板卡、模拟带宽/混叠、实盘吞吐或 Flash 验证。局部综合时序中的 OOC 输入输出缺少系统延迟，不能据此宣称整机时序通过。

## 技能原生门禁：未全部通过

使用 `readable-verilog-generator` 严格 `generated_deliverable_gate`，未运行自动 always 拆分，也未为满足泛化风格规则改变公开接口、复位或流水线。原生门禁与上述独立工具结果分开记录：

| 公共门禁 | 修改前4个采集模块 | 修改后4个采集模块 | 修改后 top |
| --- | --- | --- | --- |
| compile | passed | passed | passed |
| ast | failed | failed | failed |
| readability | failed | failed | failed |
| comment | failed | failed | failed |
| naming | failed | failed | failed |
| profile | failed | failed | failed |
| testbench | not_requested | not_requested | not_requested |
| toolchain | not_requested | not_requested | not_requested |

4个采集模块的错误数由3707变为3760，严格警告均为38；修改后 top 为1498个错误、41个严格警告。包含既有及新增代码的风格、命名、注释、格式一致性、组合源锥/操作数等诊断，不能称为“仅历史问题”或“严格门禁通过”。compile 项为 formatter AST 静态解析，不代表外部综合；各报告仍为 `delivery_ready=false`。

证据为 `_report/d4/native_before.*`、`native_after.*`、`native_top.*`。缺少原生远程/波形渲染依赖，未安装或冒充运行；本次外部验证使用工程已有的本地 Vivado/xsim 和 Qt 入口。新增/更新模块规格描述实际合同，但未宣称通过完整技能规格生成与波形渲染流水线。

## 提升后的检查

提升时校验活动源文件仍与修改前基线一致，仅复制本次任务文件；外部 Qt 源码亦先比对和备份。以测试候选与活动源码 SHA-256 一致证明实际交付对应已执行测试的内容。最终运行 `verify_session_contract.py` 检查15份 Qt 源码/构建文件同步、IP/BD 会话端口和顶层连接，并执行 `git diff --check`。仅提交本次任务文件，保留既有未跟踪 `nlviewcommon.logfile`。

最终差异检查清除了测试台一行空白行的尾部空格，并统一该文件行尾；已比较确认非空白字节完全一致，未因此重复执行功能仿真。32份 IP/XDC/IQ 源文件与修改前哈希保持一致。
