# fdma_frame_wr 模块规范

> RTL: `fdma_frame_wr.v`

## 1. 模块目的

保持请求直至接单、按拍握手并在全部写应答完成后发布帧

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
| `source_fault` | input | 1 | clk | control_or_data | 源缺拍或溢出；故障块不得发布 |
| `cfg_apply` | input | 1 | clk | control_or_data | FIFO 排空且写端空闲时提交配置 |
| `cfg_frame_beats` | input | [ 15:0] | clk | control_or_data | 新块长度，单位为 256 bit 拍 |
| `fifo_dout` | input | [255:0] | clk | control_or_data | 当前队首数据 |
| `fifo_empty` | input | 1 | clk | control_or_data | FIFO 为空或尚未退出复位 |
| `fifo_rd_en` | output | 1 | clk | control_or_data | 当前实际数据拍已被 FDMA 接收 |
| `frame_wr_cnt` | output | [ 31:0] | clk | control_or_data | 已完成且允许主机消费的累计块数 |
| `write_timeout` | output | 1 | clk | control_or_data | 无进展超时，锁存到复位 |
| `state_debug` | output | [  1:0] | clk | control_or_data | 0 等块、1 等接单、2 送数、3 等应答 |
| `fdma_waddr` | output | [ 31:0] | clk | control_or_data | 当前槽起始字节地址，事务期间保持 |
| `fdma_wareq` | output | 1 | clk | control_or_data | 等待 FDMA 接单的持续请求 |
| `fdma_wsize` | output | [ 15:0] | clk | control_or_data | 本块总拍数 |
| `fdma_wbusy` | input | 1 | clk | control_or_data | 在途标志，拉低表示写应答收齐 |
| `fdma_wdata` | output | [255:0] | clk | control_or_data | 当前真实数据或故障补零数据 |
| `fdma_wvalid` | output | 1 | clk | control_or_data | 当前发送拍有效 |
| `fdma_wready` | input | 1 | clk | control_or_data | FDMA 本拍接受数据 |
| `cfg_slot_bytes` | input | [31:0] | clk | control_or_data | 新槽跨度，等于有效帧字节数 |
| `cfg_last_addr` | input | [31:0] | clk | control_or_data | 新环最后一槽起始地址 |
| `cfg_start_addr` | input | [31:0] | clk | control_or_data | 按累计帧序号计算的下一槽地址 |

## 5. 周期行为与延迟

- 四阶段分别等待数据来源、busy接单、valid&&ready传输、busy撤销表示应答完成。
- RUNTIME_GEOMETRY默认0保持固定槽行为；窗口路径开启后，仅空闲且FIFO为空时接受cfg_apply。
- 动态配置提交帧拍数、槽跨度、下一槽地址及末槽地址；正常完成按当前跨度推进，末槽回卷FRAME_BASE。
- 源故障或超时后排空已有FIFO数据，必要时补零完成已承诺事务；坏帧不增加累计游标。
- 尚未发起事务即进入故障时，在空闲态丢弃FIFO残留，避免STOP永久等待；在途状态仍遵守反压。

## 6. WaveDrom 时序图

### 窗口采集控制阶段

配置和DDR阶段按功能压缩，仅说明合同，不是仿真或实测波形。

![窗口采集控制阶段](waveforms/fdma_frame_wr_window-contract.svg)

- WaveJSON：[fdma_frame_wr_window-contract.json5](waveforms/fdma_frame_wr_window-contract.json5)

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

- 规格模块：`fdma_frame_wr`
- RTL 路径：`fdma_frame_wr.v`
- 交付要求：本文档、WaveJSON 和 SVG 必须与同一版本规格一同发布。


## 会话扩展 2026年12月2日

frame_wr_cnt_o扩展到64位，正常整帧写应答完成时加1；原frame_wr_cnt输出低32位，produced_total输出完整计数。同步复位清除全部高低位和写地址，普通START/STOP保持累计。

```text
STOP完成 → 旧帧全部ACK → 等管理握手空闲 → 各域同步清理 → 重新就绪 → START
```
