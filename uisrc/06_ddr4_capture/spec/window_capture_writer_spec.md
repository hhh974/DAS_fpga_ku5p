# window_capture_writer 模块规范

> RTL: `window_capture_writer.v`

## 1. 模块目的

J8外部沿触发的窗口、延迟、可选幅相/原始CHA组包及DDR环写入

## 2. 参数

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `FRAME_BEATS` | 157 | 初始窗口 256 bit 拍数；运行时由配置替换 |
| `SLOT_BYTES` | 5024 | 初始窗口字节数，等于 FRAME_BEATS * 32 |
| `N_FRAMES` | 427236 | 初始环槽容量 |
| `FRAME_BASE` | 0x00100000 | DDR 首个数据槽地址 |
| `STALL_CYCLES` | 333250 | UI 域写事务无进展周期上限 |

## 3. 时钟与复位

- `clk_adc`：ADC/JESD 250 MHz，上升沿处理所选数据源的相邻两个样点；`rstn_adc` 为该域低有效同步复位。
- `ui_clk`：DDR UI 时钟，上升沿处理 FIFO 读出与 FDMA；`ui_rstn` 为该域低有效同步复位。本模块没有 host_clk 域。

## 4. 接口信号规范

| 信号 | 方向 | 位宽 | 时钟域 | 语义角色 | 描述 |
| --- | --- | --- | --- | --- | --- |
| `clk_adc` | input | 1 | clk_adc | clock | 相邻两个幅相样点的处理时钟 |
| `rstn_adc` | input | 1 | clk_adc | reset | ADC 域低有效同步复位 |
| `enable` | input | 1 | clk_adc | control_or_data | 武装电平；撤销后完成已开始的窗口 |
| `sync_fpga` | input | 1 | clk_adc | control_or_data | J8 异步同步脉冲，识别上升沿 |
| `cfg_samples_adc` | input | [31:0] | clk_adc | control_or_data | 当前运行固定的窗口样点数 |
| `cfg_delay_adc` | input | [31:0] | clk_adc | control_or_data | 同步沿之后增加的4ns延迟周期数 |
| `cfg_slot_count_adc` | input | [31:0] | clk_adc | control_or_data | 当前紧密环容量 |
| `valid` | input | 1 | clk_adc | control_or_data | 本拍相邻两个幅相样点同时有效 |
| `mag0` | input | [ 15:0] | clk_adc | control_or_data | 同一路的前一个时间样点幅度 |
| `ph0` | input | [ 15:0] | clk_adc | control_or_data | 同一路的前一个时间样点相位 |
| `mag1` | input | [ 15:0] | clk_adc | control_or_data | 同一路的后一个时间样点幅度 |
| `ph1` | input | [ 15:0] | clk_adc | control_or_data | 同一路的后一个时间样点相位 |
| `ui_clk` | input | 1 | ui_clk | clock | FIFO 读端及 FDMA 写入时钟 |
| `ui_rstn` | input | 1 | ui_clk | reset | UI 域低有效同步复位 |
| `cfg_apply_ui` | input | 1 | ui_clk | control_or_data | 排空后提交写端运行时几何 |
| `cfg_samples_ui` | input | [31:0] | ui_clk | compatibility | 保留旧接口；写拍数改由cfg_slot_bytes_ui/32确定，综合时无负载 |
| `cfg_slot_bytes_ui` | input | [31:0] | ui_clk | control_or_data | 一个窗口的字节数 |
| `cfg_first_addr_ui` | input | [31:0] | ui_clk | control_or_data | 累计帧游标所对应的下一个写地址 |
| `cfg_last_addr_ui` | input | [31:0] | ui_clk | control_or_data | 当前环最后一槽的起始地址 |
| `consumed_blocks_ui` | input | [ 31:0] | ui_clk | control_or_data | 主机已消费块数，允许一次前进多个块 |
| `fdma_waddr` | output | [ 31:0] | ui_clk | control_or_data | 当前环形槽起始字节地址 |
| `fdma_wareq` | output | 1 | ui_clk | control_or_data | 持续请求，等待 busy 接单 |
| `fdma_wsize` | output | [ 15:0] | ui_clk | control_or_data | 本块长度，单位为 256 bit 拍 |
| `fdma_wbusy` | input | 1 | ui_clk | control_or_data | 写事务在途，拉低表示应答结束 |
| `fdma_wdata` | output | [255:0] | ui_clk | control_or_data | 当前发送数据拍 |
| `fdma_wvalid` | output | 1 | ui_clk | control_or_data | 当前拍有效，与 ready 同高才传输 |
| `fdma_wready` | input | 1 | ui_clk | control_or_data | FDMA 本拍接受数据 |
| `st_frame_wr_cnt` | output | [ 31:0] | ui_clk | control_or_data | 已写完并允许发布的累计块数 |
| `st_fifo_overflow` | output | 1 | ui_clk | control_or_data | FIFO 溢出故障，锁存后同步到 UI 域 |
| `st_sample_gap` | output | 1 | ui_clk | control_or_data | 块内源样点缺拍故障，锁存到复位 |
| `st_capture_active` | output | 1 | ui_clk | control_or_data | ADC 块采集进行中，同步到 UI 域 |
| `st_write_timeout` | output | 1 | ui_clk | control_or_data | 底层写事务无进展超时 |
| `st_ring_full` | output | 1 | ui_clk | control_or_data | 环满锁存，需显式停启并已有空槽才能恢复 |
| `st_idle` | output | 1 | ui_clk | control_or_data | 整链连续四个 UI 周期确认空闲 |
| `st_armed` | output | 1 | ui_clk | control_or_data | 当前可以接受新的外部同步沿 |
| `st_trigger_overrun` | output | 1 | ui_clk | control_or_data | 窗口/延迟阶段出现额外同步沿 |
| `st_writer_state` | output | [  1:0] | ui_clk | control_or_data | 底层写入状态，保留原有调试编码 |
| `cfg_raw_adc_adc` | input | 1 | clk_adc | configuration | START握手提交的模式，整段运行保持 |
| `raw_adc_valid` | input | 1 | clk_adc | validity | 与JESD解包后的原始样点同拍 |
| `raw_adc_sample0` | input | [13:0] | clk_adc | data | CHA较早的14位补码样点 |
| `raw_adc_sample1` | input | [13:0] | clk_adc | data | CHA下一时刻的14位补码样点 |

## 5. 周期行为与延迟

- sync_fpga两级同步并检测上升沿，持续高电平仅产生一次触发。未武装时的边沿忽略。
- 识别沿E，增加延迟D后，从E+D+1采样N/2个连续周期；每周期两个所选源的样点。
- N为8个源点倍数，8..251200，默认5000。窗口仍接收N/2个连续源周期。幅相保留相对索引0、4、8等共N/4点，每8个32位输出点组成256bit；原始八对16位样点组成256bit，先到点置低位。
- 原始14位补码先符号扩展到16位；若N不是16的倍数，末拍低128位为最后8点，高128位补零。组包不新增有效样点或改变窗口时长。
- 逐拍检查所选源valid，包括幅相被丢弃的周期和最后一个源周期；原始模式不受算法valid缺拍影响，幅相模式不受raw_adc_valid影响。
- 原始模式不自动补偿DSP流水线延迟；两个模式的光路/算法延迟应分别标定。
- 仅进入实际采样时预留一个槽；延迟期间STOP取消，不产生虚假预留。采样期间STOP完整收尾。
- 窗口/延迟期间额外上升沿锁存overrun，当前窗口仍完成，随后不再接触发；新一轮STOP/START清除。
- 累计预留减消费达到配置槽数时拒绝下一窗口，不覆盖旧数据；ACK本身不解除环满。
- 缺拍/溢出/写超时锁存且坏帧不发布；u_fifo及u_writer层次保持。
- `armed_now_adc` 和 `capture_running_adc` 先在 ADC 源域寄存为 `armed_status_adc`、`capture_running_status_adc`，再进入原 UI 两级状态同步器。这样消除组合逻辑直接驱动同步器的 CDC-10；对外状态观察多一拍 ADC 延迟，实际触发、延迟、采样及 STOP 优先级不变。

## 6. WaveDrom 时序图

### 窗口采集控制阶段

配置和DDR阶段按功能压缩，仅说明合同，不是仿真或实测波形。

![窗口采集控制阶段](waveforms/window_capture_writer_window-contract.svg)

- WaveJSON：[window_capture_writer_window-contract.json5](waveforms/window_capture_writer_window-contract.json5)

### 原始数据末拍的周期关系

以下为 N=8、valid 连续且 FIFO 未满的最小窗口。表中动作均发生在该列的 ADC 时钟上升沿；它是接口时序说明，不是仿真截图。

| 动作 | T0 | T1 | T2 | T3 | T4 |
| --- | --- | --- | --- | --- | --- |
| 接受的原始样点 | S0/S1 | S2/S3 | S4/S5 | S6/S7 | 无 |
| 采样前 pair_index | 0 | 1 | 2 | 3 | — |
| 更新 packed_beat_adc | — | — | — | 低128位为S0..S7，高128位为0 | 保持 |
| FIFO 写入 | — | — | — | — | 写入上述256位拍 |

其中每个 S 为符号扩展后的16位值，S0位于 `[15:0]`、S7位于 `[127:112]`。N=16时在第八对样点处形成完整拍，无补零；N=24时先形成一个完整拍，再形成上述半有效末拍。FDMA拍数统一取 `cfg_slot_bytes_ui/32`，不再按幅相格式推导。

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

- 规格模块：`window_capture_writer`
- RTL 路径：`window_capture_writer.v`
- 交付要求：本文档、WaveJSON 和 SVG 必须与同一版本规格一同发布。


## 会话扩展 2026年12月2日

session_pause/cursor_idle用于消费位置完整CDC握手结束后的清理准入。produced_total输出完整64位提交计数。INIT通过原同步复位接口清除ADC预留/消费副本、组包状态和FIFO；不改变同步沿到首对样点时序。

```text
STOP完成 → 旧帧全部ACK → 等管理握手空闲 → 各域同步清理 → 重新就绪 → START
```

## 四倍幅相抽取合同

FIR/CORDIC保持全速，抽取相位随每个窗口从0开始。pair_index_adc继续表示源样点对索引；sample_pair_adc保留全速观测。polar_first_adc保存较早的抽取点，polar_pair_adc组合两个间隔8ns的输出点。pack_shift_adc保存该点对之前的三对。不得拆分此多目标时序过程而改变旧值语义。

窗口结束时按1、2、3、4个输出点对补齐256位，较早点在低位；末拍必须等待最后源周期valid确认。N=8示例如下，表为接口合同而非实测波形。

| ADC沿 | T0 | T1 | T2 | T3 | T4 |
| --- | --- | --- | --- | --- | --- |
| 源点 | 0/1 | 2/3 | 4/5 | 6/7 | 窗外 |
| 保留点 | 0 | — | 4 | — | — |
| 组包 | 保存点0 | 保持 | 组成点0/4 | 低64位有效，高192位零 | 保持 |
| FIFO写 | — | — | — | — | 一拍 |

STOP仍完成N/2个源周期。输出帧尺寸由N/4推导，窗口时长始终N*2ns，触发延迟仍D*4ns。幅相源缺拍仍为硬故障，不能用抽取使能替代源valid。
