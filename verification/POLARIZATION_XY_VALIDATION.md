# 双偏振 RAW 开发分支验证记录

日期：2026-12-05。源码父版本 `c0dd781`，功能比较基线 `3a8220c`。
工具：Windows、Python 3.13、Vivado/xsim 2026.1；目标 `xcku5p-ffvb676-2-i`。
独立工作树：`D:/vivado_project/H7_KU5P_XY`。原活动工程没有被替换。

本文记录源码开发阶段的检查。后续 CDC 修复、20 组复测以及完整综合、实现、时序和
位流导出另见[整片构建记录](POLARIZATION_XY_FULL_BUILD_20261205.md)，不与本阶段结果混记。

这是 FPGA 源码开发版本，不是已完成板级验收的固件。以下分别记录独立功能验证、
Vivado 检查和技能原生门禁；三者不能互相代替。具体接口见
[工程说明](../docs/POLARIZATION_XY_ENGINEERING.md)。

## 独立模型和接口静态检查

- `python -X utf8 verification/polarization_xy_model.py`：通过全部 94,200 个
  模式/合法长度组合（三模式各 31,400 个），验证字节数、槽跨度、容量、地址、
  XY 有符号交织，以及累计积压示例的 750 拍需求。
- `python -X utf8 verification/verify_axi_lite_reg.py`：通过原工程接口、器件、
  Gen3 x8、DDR 型号和源文件引用检查。
- `python -X utf8 verification/verify_session_contract.py`：通过 896 位快照、
  完整 32 位模式、FDMA 错误端口及 BD 连线、FIFO 计数配置和 ILA 探针检查。
  不把历史 Qt 文件与外部工作目录一致视为 V3 兼容性证据。
  原脚本的外部 Qt 镜像比对发现差异，该项保留为 `--compare-live-host` 独立检查，
  没有报告为通过，也没有覆盖外部 Qt 文件。
- `python -X utf8 verification/window_capture_model.py`：旧幅相几何及四取一规则通过。

## 独立 xsim 仿真

所有列出的测试使用实际 RTL 和 AMD XPM。窗口及会话最终复测使用本次 FIFO 综合
导出的 `fifo_256x512_sim_netlist.v`，不是自制 FIFO 替身；FDMA 错误测试使用真实
`ui_FDMA`、仲裁器和 AXI RAM 应答模型。主机和 ADC/UI 时钟不同频、不同相。

| 测试 | 验证内容 | 结果 |
| --- | --- | --- |
| `tb_jesd_error_alignment` | 16 个错误位、提前一拍到样点输出的对齐、valid 间断 | 通过 |
| `tb_config_xy` | 64 位取模、配置旧/新整组同拍观察、START 冻结、非法高位模式、未读时改 D、计算中迟到故障 | 通过 |
| `tb_fdma_response_error` | 默认 625 拍首/末 B 错误、真实残拍后补零、等待接单保持请求、未发事务丢弃、邮箱拥有者错误 | 通过 |
| `tb_raw_xy_capture` 模式 0 | N=8/16/24/5000/50000/251200、逐样点符号扩展及 XY 顺序、DDR 回卷、延迟保护、环满触发准入 | 通过 |
| `tb_raw_xy_capture` 模式 1/2/5 | valid=1 时窗口首拍 X 错误、末拍 Y 错误、首拍高字节 Y 错误均不发布 | 通过 |
| `tb_raw_xy_capture` 模式 3 | 已发事务后源永久断供，仍补齐已承诺 W 拍并排空，P 不变 | 通过 |
| `tb_raw_xy_capture` 模式 4 | 下游停写导致 FIFO 溢出、停止排空、P 不变、高水位恰为 512 | 通过 |
| `tb_window_capture` 模式 0..9 | 原模式 0/1 的数据、尾拍、停止、故障及被丢弃末周期有效性 | 通过 |
| `tb_capture_adc_reset` / `tb_session_window` | 实际 FIFO/XPM、INIT 复位隔离、时钟停止、未读保护、旧会话 ACK、地址与模式切换 | 通过 |
| `tb_capture_session` | 28 字快照、迟到错误阻止 clear、清理前旧 ID/P/C 保留、清理后失败无效、源故障前缀 ACK、写故障 ACK 拒绝 | 通过 |
| `tb_axi_lite_reg` | 85 次写、111 次读，模式 2/非法模式、28 字读取、R 反压保持、能力寄存器 | 通过 |
| `tb_window_config` / `tb_fdma_window_boundary` / `tb_continuous_ring` | 原几何配置、真实 FDMA 4 KiB 突发边界、旧连续环 | 通过 |
| `tb_ddr_dci_startup` / `tb_clk_freq_meter_cdc` / `tb_spi_output_timing` | 原启动、频率观测 CDC 和 SPI 时序 | 通过 |

最终窗口日志在 `D:/vbuild/xy_netlist`、`D:/vbuild/xy_legacy_netlist`，
会话日志在 `D:/vbuild/xy_session_netlist`；其它独立测试日志在 `D:/vbuild/xy_sim`
及 `D:/vbuild/xy_legacy`。模型、原始技能报告、综合报告存于本工作树
`_report/polarization_xy`。这些临时产物遵守 Git 忽略规则；仓库保留可重跑脚本及
[日志摘要、校验值和逐文件原生门禁矩阵](POLARIZATION_XY_EVIDENCE.json)。

最初使用厂商行为 FIFO 的回归也通过；该模型提示不模拟独立时钟同步延迟，
因此又以综合后的 FIFO 功能网表复测窗口、会话及连续采集链。不能将行为模型结果代替最终网表结果。

## Vivado 工程检查

`scripts/prepare_polarization_xy.tcl` 已完成 BD 校验、两项自定义 IP 接口升级、
wrapper 重生成、FIFO 计数端口和新增 ILA 探针生成。

FIFO 独立综合通过，0 错误、0 critical warning、0 warning；功能网表已用于上述复测。
最终 `project_corrected.log` 中完整顶层 RTL 展开通过：0 错误、0 critical warning、
334 条 warning。厂商未连接端口、既有端口宽度和加密 IP 等告警仍保留在日志中。
最终 `modules_final.log` 中 `capture_window_config`、`capture_session_control`、
`window_capture_writer`、`ui_FDMA`、`axi_lite_reg` 五个顶层均独立综合通过，
合计 0 错误、0 critical warning；普通综合告警不等于已完成实现或时序验收。

顶层检查临时将未生成 OOC checkpoint 的 IP 改为读取厂商实际 RTL，FIFO 保留
已有综合边界，随后恢复各 IP 的原综合模式。`synth_design -rtl -rtl_skip_ip
-rtl_skip_constraints` 不检查物理约束，加密厂商核仍受工具黑盒边界限制。
这证明本次工程 RTL 可展开及接口可连接，不能称为整片 FPGA 完成映射综合或实现。
命令语义依据 [AMD UG835](https://docs.amd.com/r/2024.2-English/ug835-vivado-tcl-commands/synth_design)。

此前的检查尝试曾因缺少新工作树的 OOC checkpoint、对子 IP 单独生成、以及非实例化
FIFO 的 scoped XDC 而失败或告警；相关原日志保留，最终脚本已改用正确生成范围和约束范围。
早期带物理约束的 RTL 展开出现 13 条引脚 LOC 严重告警，不能算物理约束通过。
最终检查跳过物理约束，独立模块仅加载实际实例化的 FIFO 约束；没有掩盖或改写先前结果。
验证留下的无效顶层 `EXTENDED_CONFIG` 参数覆盖已清除；该参数只对独立模块生效，
最终顶层日志中的 unused generic 告警没有改变顶层逻辑。工程文件保留原 OOC 运行配置。
整理后再次用 Vivado 打开 XPR，核对顶层、ILA define、无遗留 generic、BD 已验证状态、
896/32 位接口和 OOC 模式，并检查三个 Tcl 文件语句完整性，全部通过。

## readable-verilog-generator 原生八项门禁

对基线的 11 个 RTL 文件及改动后的 RTL/testbench 执行了严格
`scripts.python.validation.generated_deliverable_gate`，没有使用宽松模式批准输出。
**原生交付门禁未通过，不能标为八项全通过。**

| 原生项 | 观测结果 |
| --- | --- |
| compile | 其它被扫描文件通过；`ui_FDMA` 在基线和新代码中均有 formatter AST 的 unsupported_construct 诊断 |
| ast | 改动的设计 RTL 未通过；被识别为 testbench 的文件为 passed，不能当作完整语义证明 |
| readability | 设计 RTL 未通过，包含布局、命名约定、组合锥预算和接口识别等诊断 |
| comment | 未通过，部分新/旧声明和 testbench 注释位置不满足严格配置 |
| naming | 设计 RTL 未通过；保留工程规定的公共端口、参数、层次和调试名称 |
| profile | 部分通过，按逐文件 JSON 记录 |
| testbench | 原生报告为 not_requested；上面的 xsim 属于独立验证 |
| toolchain | 原生报告为 not_requested；上面的 Vivado 属于独立验证 |

`ui_FDMA` 原生解析诊断位于既有 `assign M_AXI_AWID = M_AXI_ID`，同一文件已经由
实际 xvlog/xelab 编译并参与 FDMA 错误仿真。两种证据分别保留，不把原生解析失败改写成通过。
未执行自动 always 拆分，也没有为满足通用命名或组合锥规则插入额外数据流水。

每个改动模块附同名 `_spec.md` 和 WaveJSON。配置的 WaveDrom 渲染器在本机缺失，
安装请求尚未获得确认，因此 SVG 渲染未完成；规格文件明确标为合同稿。
原生规格交叉检查另外对参数化端口宽度和函数 `bit_depth` 报告了 8 项未声明端口，
这些名称并非 RTL 外部端口，未向合同添加虚假端口来消除报告。

## 源码阶段尚未完成的验收

- 本阶段未进行整片布局布线、时序收敛或 bitstream 生成；后续状态以整片构建记录为准。
  下载和上板测试仍未执行。
- FIFO 仍为 512 拍；无损吞吐、短窗帧率、PCIe 读写争用和实际高水位需要板测。
- 未进行 X/Y 频带内相对时延、相位残差和 JESD 重建重复性校准；RAW 代码不做偏振融合。
- 历史 Qt 程序使用 V2，未升级为本分支的 V3 主机；历史位流也不是本次源码的产物。
- 原生风格门禁及规格 SVG 渲染仍有上述未完成项。本提交必须描述为功能验证过的开发分支，
  不得描述为全部质量门禁、实现或板级验收通过的发行版。
