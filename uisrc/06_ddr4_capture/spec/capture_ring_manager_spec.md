# capture_ring_manager 模块规范

> RTL: `capture_ring_manager.v`

## 1. 模块目的

DDR状态邮箱发布、主机ACK轮询及合法消费游标推进

## 2. 参数

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| — | — | 本模块没有可配置参数。 |

## 3. 时钟与复位

- 时钟：`{"name": "clk", "edge": "posedge", "additional_domains": ["host_clk", "ui_clk", "clk_adc"]}`
- 复位：`{"name": "rstn", "active": "low", "synchronous": true}`

## 4. 接口信号规范

| 信号 | 方向 | 位宽 | 时钟域 | 语义角色 | 描述 |
| --- | --- | --- | --- | --- | --- |
| `clk` | input | 1 | clk | clock | FDMA UI 域时钟 |
| `rstn` | input | 1 | clk | reset | 低有效同步复位 |
| `produced_blocks` | input | [ 31:0] | clk | control_or_data | DDR 已提交的累计正常块数 |
| `capture_active` | input | 1 | clk | control_or_data | 采集端正在接收一个数据块 |
| `capture_idle` | input | 1 | clk | control_or_data | 采集写入链已经排空 |
| `capture_faults` | input | [  3:0] | clk | control_or_data | 采集故障位，保留现有状态包布局 |
| `command_sequence` | input | [ 15:0] | clk | control_or_data | 主机命令累计序号，写入状态高位 |
| `consumed_blocks` | output | [ 31:0] | clk | control_or_data | 合法 ACK 确认的累计消费游标 |
| `ready` | output | 1 | clk | control_or_data | ACK 初始化完成且无邮箱故障 |
| `ack_error` | output | 1 | clk | control_or_data | ACK 魔数、版本或消费范围错误 |
| `read_timeout` | output | 1 | clk | control_or_data | ACK 读事务无进展超时 |
| `write_timeout` | output | 1 | clk | control_or_data | 邮箱写事务无进展超时 |
| `meta_waddr` | output | [ 31:0] | clk | control_or_data | ACK 地址 0x00 或状态地址 0x20 |
| `meta_wareq` | output | 1 | clk | control_or_data | 持续写请求，等待 busy 接单 |
| `meta_wdata` | output | [255:0] | clk | control_or_data | 一个完整邮箱数据拍 |
| `meta_wvalid` | output | 1 | clk | control_or_data | 本拍元数据有效 |
| `meta_wbusy` | input | 1 | clk | control_or_data | 元数据写事务进行中 |
| `meta_wready` | input | 1 | clk | control_or_data | 本拍元数据被接收 |
| `fdma_raddr` | output | [ 31:0] | clk | control_or_data | ACK 邮箱字节地址 |
| `fdma_rareq` | output | 1 | clk | control_or_data | 等待接单时保持读请求 |
| `fdma_rsize` | output | [ 15:0] | clk | control_or_data | 固定读取一拍 |
| `fdma_rready` | output | 1 | clk | control_or_data | 当前状态允许接收 ACK 数据 |
| `fdma_rbusy` | input | 1 | clk | control_or_data | FDMA 读事务进行中 |
| `fdma_rdata` | input | [255:0] | clk | control_or_data | 当前读出的 ACK 数据 |
| `fdma_rvalid` | input | 1 | clk | control_or_data | 当前读数据有效 |
| `window_slot_bytes` | input | [31:0] | clk | control_or_data | 当前窗口字节数 |
| `window_slot_count` | input | [31:0] | clk | control_or_data | 当前环可容纳的完整窗口数 |
| `window_flags` | input | [4:0] | clk | control_or_data | flags[14:10]：armed/overrun/config_error/config_busy/raw_adc |

## 5. 周期行为与延迟

- ACK在复位后初始化一次，地址0；状态地址0x20，每次32字节，快照在写事务内稳定。
- WINDOW_MODE默认0保持旧连续流协议1；开启后幅相四取一使用版本6、原始ADC模式使用版本3，槽跨度/容量由运行时配置输入。
- 原始模式flags.bit14=1；模式、版本、stride及游标一起锁定进32字节快照，不在写事务中途更换。
- ACK魔数和版本保持ACK1/1，消费增量不得超过已提交数量；拒绝回退及超前ACK。
- flags原有低10位与高16位命令序号保留，窗口模式将window_flags映射到14:10。

## 6. WaveDrom 时序图

### 窗口采集控制阶段

配置和DDR阶段按功能压缩，仅说明合同，不是仿真或实测波形。

![窗口采集控制阶段](waveforms/capture_ring_manager_window-contract.svg)

- WaveJSON：[capture_ring_manager_window-contract.json5](waveforms/capture_ring_manager_window-contract.json5)

## 7. 边界、反压与错误

- STOP/配置/触发交界按文档优先级处理；半帧不作为正常帧发布。
- 环尾、32位累计游标回卷、参数非法和总线反压须有对应验证。

## 8. CDC 与综合约束

- 保留项目复位、数据格式及FDMA握手合同，旧公开接口不因通用命名规则而改名。
- 跨域多位配置使用稳定载荷握手；异步同步脉冲仅第一同步级设输入false-path。
- 本合同不宣称实现时序或上板验证已经通过。

## 9. 验证与验收

- tb_window_capture：真实XPM/FIFO，独立采样点黄金值，窗口、延迟、满环和ACK。
- AXI-Lite协议回归及静态BD/IP-XACT/XPR/XDC核对。
- 原生技能门禁与本地Vivado检查分开记录，不用静态解析代替仿真。

## 10. 可追溯性

- 规格模块：`capture_ring_manager`
- RTL 路径：`capture_ring_manager.v`
- 交付要求：本文档、WaveJSON 和 SVG 必须与同一版本规格一同发布。


## 会话扩展 2026年12月2日

SESSION_MODE=1时关闭DDR ACK轮询，session_consumed为完整控制器验证的消费低位，状态版本为幅相6/原始5。session_pause阻止空闲时新发布；mailbox_idle表示读写状态及底层无在途事务。meta_wareq在rstn=0时屏蔽，防止局部清理时向仍运行的仲裁器提交新请求。默认SESSION_MODE=0保留DDR ACK测试路径；其幅相布局同样采用四取一协议6。

```text
STOP完成 → 旧帧全部ACK → 等管理握手空闲 → 各域同步清理 → 重新就绪 → START
```
