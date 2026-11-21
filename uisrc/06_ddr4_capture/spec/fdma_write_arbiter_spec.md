# fdma_write_arbiter 模块规范

> RTL: `fdma_write_arbiter.v`

## 1. 模块目的

数据块与元数据共享 FDMA 写端口；元数据只在事务边界获得优先权。

## 2. 参数

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| — | — | 本模块没有可配置参数。 |

## 3. 时钟与复位

- 时钟：`{"name": "clk", "edge": "posedge", "additional_domain": "none"}`
- 复位：`{"name": "rstn", "active": "low", "synchronous": true, "ui_reset": "not applicable"}`

## 4. 接口信号规范

| 信号 | 方向 | 位宽 | 时钟域 | 语义角色 | 描述 |
| --- | --- | --- | --- | --- | --- |
| `clk` | input | 1 | clk | clock | FDMA/UI 域采样时钟 |
| `rstn` | input | 1 | clk | reset | 低有效同步复位，清除事务及锁存故障 |
| `data_waddr` | input | 32 | clk | control_or_data | 数据块通道：写字节地址，事务期间保持 |
| `data_wsize` | input | 16 | clk | control_or_data | 数据块通道：写长度，单位为 256 bit 数据拍 |
| `data_wareq` | input | 1 | clk | control_or_data | 数据块通道：写请求，保持至 busy 接单 |
| `data_wdata` | input | 256 | clk | control_or_data | 数据块通道：当前 256 bit 写数据 |
| `data_wvalid` | input | 1 | clk | control_or_data | 数据块通道：写数据有效，与 ready 同高才传输 |
| `data_wbusy` | output | 1 | clk | status | 数据块通道：FDMA 写事务进行中，拉低表示应答收齐 |
| `data_wready` | output | 1 | clk | status | 数据块通道：FDMA 本拍接受写数据 |
| `meta_waddr` | input | 32 | clk | control_or_data | 元数据通道：写字节地址，事务期间保持 |
| `meta_wareq` | input | 1 | clk | control_or_data | 元数据通道：写请求，保持至 busy 接单 |
| `meta_wdata` | input | 256 | clk | control_or_data | 元数据通道：当前 256 bit 写数据 |
| `meta_wvalid` | input | 1 | clk | control_or_data | 元数据通道：写数据有效，与 ready 同高才传输 |
| `meta_wbusy` | output | 1 | clk | status | 元数据通道：FDMA 写事务进行中，拉低表示应答收齐 |
| `meta_wready` | output | 1 | clk | status | 元数据通道：FDMA 本拍接受写数据 |
| `fdma_waddr` | output | 32 | clk | status | 写字节地址，事务期间保持 |
| `fdma_wsize` | output | 16 | clk | status | 写长度，单位为 256 bit 数据拍 |
| `fdma_wareq` | output | 1 | clk | status | 写请求，保持至 busy 接单 |
| `fdma_wdata` | output | 256 | clk | status | 当前 256 bit 写数据 |
| `fdma_wvalid` | output | 1 | clk | status | 写数据有效，与 ready 同高才传输 |
| `fdma_wbusy` | input | 1 | clk | control_or_data | FDMA 写事务进行中，拉低表示应答收齐 |
| `fdma_wready` | input | 1 | clk | control_or_data | FDMA 本拍接受写数据 |

## 5. 周期行为与延迟

- NONE/DATA/META 编码保持 0/1/2；只有无主阶段才接受新仲裁。
- 同拍两种请求同时存在时元数据优先，元数据写长度固定一拍。
- 事务被选中后保持拥有者，必须见过 busy 高电平，再等 busy 拉低才释放。
- 忙碌期间的新高优先级请求不抢占当前数据块，未获权通道的 busy/ready 始终为低。

## 6. WaveDrom 时序图

### 元数据优先及事务保持

同时请求时元数据先获权；只有已见 busy 高且随后 busy 低才允许切换拥有者。 本图为设计说明，不是仿真、物理 CDC 或上板证据。

![元数据优先及事务保持](waveforms/fdma_write_arbiter_transaction-phases.svg)

- WaveJSON：[fdma_write_arbiter_transaction-phases.json5](waveforms/fdma_write_arbiter_transaction-phases.json5)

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

- 规格模块：`fdma_write_arbiter`
- RTL 路径：`fdma_write_arbiter.v`
- 交付要求：本文档、WaveJSON 和 SVG 必须与同一版本规格一同发布。

## 11. 维护布局

本次按用户列对齐规范整理端口、声明、过程赋值、连续赋值和命名例化。保留上述接口、同步复位、逐拍行为与时序图语义；状态跳转与状态任务分区清楚，等待和故障路径用中文说明。验证结果独立保存在本次改动报告中。
