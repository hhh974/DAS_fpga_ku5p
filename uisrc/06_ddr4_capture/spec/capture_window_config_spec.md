# capture_window_config 模块规范

> RTL: `capture_window_config.v`

## 1. 模块目的

主机窗口配置握手、运行时DDR几何计算及ADC武装

## 2. 参数

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| — | — | 本模块没有可配置参数。 |

## 3. 时钟与复位

- 时钟：`{"name": "host_clk", "edge": "posedge", "additional_domains": ["host_clk", "ui_clk", "clk_adc"]}`
- 复位：`{"name": "host_rstn", "active": "low", "synchronous": true}`

## 4. 接口信号规范

| 信号 | 方向 | 位宽 | 时钟域 | 语义角色 | 描述 |
| --- | --- | --- | --- | --- | --- |
| `host_clk` | input | 1 | host_clk | clock | PCIe AXI-Lite 时钟，主机命令及配置来源 |
| `host_rstn` | input | 1 | host_clk | reset | 主机域低有效同步复位 |
| `start_command` | input | 1 | host_clk | control_or_data | START 单拍，锁定本次窗口参数 |
| `stop_command` | input | 1 | host_clk | control_or_data | STOP 单拍，优先撤销运行请求 |
| `cfg_samples_host` | input | [31:0] | host_clk | control_or_data | 主机样点数，busy 期间由 AXI-Lite 拒绝修改 |
| `cfg_delay_host` | input | [31:0] | host_clk | control_or_data | 主机触发延迟，单位为 ADC 处理周期 |
| `busy_host` | output | 1 | host_clk | control_or_data | 配置开始至停止排空完成期间保持高 |
| `ready_host` | output | 1 | host_clk | control_or_data | DDR 邮箱就绪的主机域同步状态 |
| `empty_host` | output | 1 | host_clk | control_or_data | 链路空闲且已发布数据全部被消费 |
| `status_host` | output | [31:0] | host_clk | control_or_data | 各域状态位同步快照，位定义见 README |
| `ui_clk` | input | 1 | host_clk | clock | DDR FDMA 时钟，几何计算及写游标所属域 |
| `ui_rstn` | input | 1 | host_clk | reset | DDR 域低有效同步复位 |
| `ready_ui` | input | 1 | ui_clk | control_or_data | DDR 邮箱初始化完成且无邮箱通道故障 |
| `idle_ui` | input | 1 | ui_clk | control_or_data | ADC、FIFO 和 FDMA 全链路已经排空 |
| `produced_ui` | input | [31:0] | ui_clk | control_or_data | 已完成写应答的累计正常帧数，低32位 |
| `consumed_ui` | input | [31:0] | ui_clk | control_or_data | 主机已确认接收的累计帧数，低32位 |
| `fault_status_ui` | input | [7:0] | ui_clk | control_or_data | 溢出、缺拍、超时、环满及邮箱故障位 |
| `armed_ui` | input | 1 | ui_clk | control_or_data | 采集端可接受外部同步沿 |
| `overrun_ui` | input | 1 | ui_clk | control_or_data | 延迟或窗口内出现额外同步沿 |
| `cfg_apply_ui` | output | 1 | ui_clk | control_or_data | 几何稳定后单拍提交给 DDR 写入器 |
| `samples_ui` | output | [31:0] | ui_clk | control_or_data | 已提交的每窗口样点数 |
| `slot_bytes_ui` | output | [31:0] | ui_clk | control_or_data | 已提交的紧密槽跨度，样点数乘4字节 |
| `slot_count_ui` | output | [31:0] | ui_clk | control_or_data | 数据区可容纳的完整窗口数 |
| `first_addr_ui` | output | [31:0] | ui_clk | control_or_data | 本次 START 的下一帧写地址，保持累计位置 |
| `last_addr_ui` | output | [31:0] | ui_clk | control_or_data | 当前几何最后一个环槽的起始地址 |
| `config_error_ui` | output | 1 | ui_clk | control_or_data | 拒绝不安全或非法配置，保持到下一次 START |
| `config_busy_ui` | output | 1 | ui_clk | control_or_data | 配置计算、握手或退出确认尚未完成 |
| `clk_adc` | input | 1 | clk_adc | clock | 250 MHz 样点处理时钟，每拍两个样点 |
| `enable_adc` | output | 1 | clk_adc | control_or_data | ADC 配置载荷已确认后才拉高的武装请求 |
| `samples_adc` | output | [31:0] | clk_adc | control_or_data | 握手送达 ADC 域的稳定窗口点数 |
| `delay_adc` | output | [31:0] | clk_adc | control_or_data | 握手送达 ADC 域的稳定延迟周期数 |
| `slot_count_adc` | output | [31:0] | clk_adc | control_or_data | 握手送达 ADC 域的稳定环容量 |

## 5. 周期行为与延迟

- START捕获64位长度/延迟载荷，通过XPM稳定载荷握手送至UI域；STOP优先撤销独立运行电平。
- 配置阶段busy持续为1；仅idle且ready时提交，改变长度必须produced==consumed。
- 32拍除法计算槽数，64拍除法计算累计64位帧号的槽索引，两轮32拍移位加法计算地址。
- UI域先更新长度/跨度/首末地址，cfg_apply_ui保持一拍，然后将96位长度/延迟/槽数握手至ADC域。
- ADC配置握手完整释放后才输出enable_adc；STOP取消配置期间尚未发出的武装。
- 撤销enable后至少等待32个UI周期，再等采集链idle，翻转完成标志返回主机。
- ready、empty及各独立状态位先在UI域寄存一拍，再送两级主机域同步器，避免组合译码毛刺跨域。
- 正常停启不清累计帧号；公开游标32位回卷时内部高32位递增。

## 6. WaveDrom 时序图

### 窗口采集控制阶段

配置和DDR阶段按功能压缩，仅说明合同，不是仿真或实测波形。

![窗口采集控制阶段](waveforms/capture_window_config_window-contract.svg)

- WaveJSON：[capture_window_config_window-contract.json5](waveforms/capture_window_config_window-contract.json5)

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

- 规格模块：`capture_window_config`
- RTL 路径：`capture_window_config.v`
- 交付要求：本文档、WaveJSON 和 SVG 必须与同一版本规格一同发布。
