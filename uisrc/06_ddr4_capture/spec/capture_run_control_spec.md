# capture_run_control 模块规范

> RTL: `capture_run_control.v`

## 1. 模块目的

STOP 优先；固定等待结束并确认空闲后才允许执行暂存或本拍 START，无超时退出。

## 2. 参数

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| — | — | 本模块没有可配置参数。 |

## 3. 时钟与复位

- 时钟：`{"name": "host_clk", "edge": "posedge", "additional_domain": "source ui_clk via unchanged XPM"}`
- 复位：`{"name": "host_rstn", "active": "low", "synchronous": true, "ui_reset": "not applicable"}`

## 4. 接口信号规范

| 信号 | 方向 | 位宽 | 时钟域 | 语义角色 | 描述 |
| --- | --- | --- | --- | --- | --- |
| `host_clk` | input | 1 | host_clk | clock | 主机命令采样时钟 |
| `host_rstn` | input | 1 | host_clk | reset | 主机域低有效同步复位 |
| `start_command` | input | 1 | host_clk | control_or_data | 启动命令；排空期间合并暂存 |
| `stop_command` | input | 1 | host_clk | control_or_data | 停止命令，优先于同拍启动 |
| `ui_clk` | input | 1 | ui_clk | clock | DDR UI 时钟 |
| `idle_ui` | input | 1 | ui_clk | control_or_data | UI 域采集与写入均已空闲 |
| `run_request` | output | 1 | host_clk | status | 持续运行请求电平，排空完成后才允许重启 |

## 5. 周期行为与延迟

- 低有效同步复位优先于 STOP，STOP 优先于 START。
- 最后一个 STOP 采样沿为 E0，E1 至 E15 累加到 15，E16 起检查同步后的空闲。
- 排空中 START 合并暂存；退出当拍 START 也参与重启。重复 STOP 清除暂存并重新计时。
- 固定等待不是超时，空闲只需一拍为高；长期不空闲则保持等待。

## 6. WaveDrom 时序图

### 停止、暂存与安全重启

E0 后固定等待已省略中间周期；只有 E16 起才允许确认空闲，本图不是逐周期实测波形。 本图为设计说明，不是仿真、物理 CDC 或上板证据。

![停止、暂存与安全重启](waveforms/capture_run_control_transaction-phases.svg)

- WaveJSON：[capture_run_control_transaction-phases.json5](waveforms/capture_run_control_transaction-phases.json5)

## 7. 边界、反压与错误

- 同步复位和状态异常恢复路径与原代码一致。
- 长期反压或不满足退出条件时按原逻辑保持等待或锁存超时。
- 同拍事件优先级和非阻塞赋值的旧值语义保持。

## 8. CDC 与综合约束

- 保留原公开参数及端口名称、方向、顺序、位宽。
- 保留原时钟域、同步复位、调试编码和协议拍数，不新增流水。
- 自动 always 拆分关闭，声明初始化约定保持不变。

## 9. 验证与验收

- 针对源文件与改写候选进行二值模块时序等价检查。
- 针对默认、工程实际及有关参数边界的配置检查公开接口和子模块参数。
- FIFO/CDC/子写入器输出抽象为共同任意输入，并比较发送给这些接口的全部信号。
- 运行原生严格门禁；将未通过项和独立等价结果分别保留。

## 10. 可追溯性

- 规格模块：`capture_run_control`
- RTL 路径：`capture_run_control.v`
- 交付要求：本文档、WaveJSON 和 SVG 必须与同一版本规格一同发布。

## 11. 维护布局

本次按用户列对齐规范整理端口、声明、过程赋值、连续赋值和命名例化。保留上述接口、同步复位、逐拍行为与时序图语义；状态跳转与状态任务分区清楚，等待和故障路径用中文说明。验证结果独立保存在本次改动报告中。
