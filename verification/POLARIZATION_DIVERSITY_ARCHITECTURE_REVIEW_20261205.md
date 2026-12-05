# 双偏振原始采集架构方案检查记录

日期：2026-12-05。检查对象为 [架构方案](../docs/POLARIZATION_DIVERSITY_RAW_ARCHITECTURE_20261205.md)，基线源码提交 `3a8220c113a07b03b4319633de0fa7695d529f4b`。

本记录保留首次文档提交 `1a998c2` 的检查范围和结果；不代表后续修订已通过相同检查或 RTL 验收。当前修订及证据见 [八项审查修订记录](POLARIZATION_DIVERSITY_REVIEW_RESPONSE_20261205.md)。

本次交付是设计文档和文档索引，没有生成或修改 RTL、IP、XPR、BD、上位机代码或烧录文件。方案内模式 2、快照接口 3、896 位响应及写错误传播均为拟实施设计，不能按这些字段操作当前镜像。

## 独立数学与文档检查

使用 `python -X utf8 -` 执行内联 Python 标准库审校，独立计算几何和字节布局，并与文档表格及 JSON 示例核对。它不读取或执行 RTL 数据通路，不是 RTL 仿真或等价性证明。

| 检查 | 实际范围 | 结果 |
| --- | --- | --- |
| 窗口几何 | 全部 31400 个合法 N：8～251200、步进 8 | PASS：4N 对齐 32 字节、拍数可由 16 位表达、环槽不越界、余量小于一槽 |
| 容量示例 | N=8、5000、50000、251200 | PASS：窗口时间、payload、拍数、槽数和尾余量与表格一致 |
| 符号扩展 | 全部 16384 个 14 位码字 | PASS：数学补码值与 int16 小端字节一致 |
| 交织组包模型 | 固定随机种子 20261205 的 4096 个 256 位拍 | PASS：8 组 X/Y 的位段、字节顺序和四个 64 位周期单元一致 |
| 协议地址模型 | 新增快照 word20～27、能力区、参数区和完整响应区 | PASS：地址对齐无重叠，末字 0xEC，28×32=896 位 |
| JSON 元数据 | 文档中的模式 2 默认窗口示例 | PASS：每路点数、值总数、帧字节、通道数和每通道速率一致 |
| Markdown 源结构 | 16 个主章节、19 张表格、3 个 Mermaid 源码块 | PASS：表列一致、代码围栏成对、无 Unicode 替换字符 |
| 关键源码保护 | 17 个 RTL/IP/工程/主机文件的 SHA-256 前后比较 | PASS：全部一致 |
| 本地文档链接 | 架构方案、检查记录和索引中的 29 个本地链接 | PASS：全部目标文件存在 |
| 提交差异 | `git diff --cached --check` 及暂存路径核对 | PASS：无空白错误，仅 3 个本次文档文件 |

Mermaid 仅核对了源代码围栏与内容，未运行图形渲染器；没有把这项检查写成视觉渲染验收。

源文件哈希清单、文档审校 JSON 和索引修改前备份位于本机忽略目录 `_report/polarization_architecture_20261205/`。审校过程中曾修正文档表格内一处草稿残留文字，修正后的全文通过检查。没有为验证方案创建占位 RTL 或替代真实 IP。

## 源码核对结论

- `jesd_rx_unpack` 已提供 CHA/CHB 每周期各两个原始样点和共同 valid；活动上传路径目前只接 CHA。
- `capture_window_config` 使用 `DATA_BASE=0x00100000`、`DATA_BYTES=0x7FF00000`，现有 RAW 几何为单路 2N，而非本方案双路 4N。
- `fdma_frame_wr` 的配置拍数为 16 位；双路最大窗口 31400 拍在数值范围内。
- BD 的 DDR UI 元数据为 300 MHz，既有布线时钟报告约 3.333 ns；PCIe AXI 和 JESD 处理时钟为 250 MHz。
- BD 实例的 FDMA 突发配置为 256 拍、outstanding 为 2；源码含 4 KiB 边界分割和写应答收齐逻辑。
- 当前 `M_AXI_BRESP` 未进入 FDMA 错误判定。方案要求新增错误传播和发布抑制；本次未修复该 RTL。
- 当前会话响应为 640 位、版本 2，主机严格拒绝未知版本及大于 1 的模式；方案的版本 3 和模式 2 必须配套实施。
- 当前 FIFO XCI 为 256×512；2048 深度仅为方案评估候选，未更改 XCI，也未使用旧网表证明新深度。

## 原生技能门禁

本轮应用 `readable-verilog-generator` 的接口、时序及证据分类约定，但没有生成或修改 Verilog 交付物，因此没有运行原生门禁。

| 公共门禁 | 本轮状态 |
| --- | --- |
| compile | not_requested |
| ast | not_requested |
| readability | not_requested |
| comment | not_requested |
| naming | not_requested |
| profile | not_requested |
| testbench | not_requested |
| toolchain | not_requested |

历史版本的原生门禁与独立实现结果见 [基线构建记录](POLAR_125M_SPI4_BUILD_20261203.md)，未将其作为本方案新设计的通过证据。

## 交付边界

本轮未执行新版 RTL 仿真、主机编译/测试、Vivado 综合、布局布线、时序分析、BIT 生成、下载 FPGA、Flash 烧录或光路实验。正式实施和验收按架构方案第 13、14 节进行。

本地 Git 只提交架构方案、该检查记录和 `docs/README.md` 索引。已有未跟踪文件 `nlviewcommon.logfile` 保留在原位，不纳入本次提交。
