# capture_window_config 模块规格

双偏振工程合同，2026-12-05。RTL：`uisrc/06_ddr4_capture/capture_window_config.v`。

文本和 WaveJSON 合同稿；SVG 渲染门禁未完成，不作为原生技能规格发布通过证据。

## 行为与时序

- EXTENDED_CONFIG=1使用完整32位模式和权威P64/C64；模式/N/D由START原子锁定。
- U_ADDR唯一边沿提交mode/N/D/stride/S/first/last和ADC载荷；同拍快照读完整旧组，下一拍读完整新组。
- 改N、模式或D都要求停止排空且P64=C64，提交前复核故障；ADC握手完成后才武装。

## 时钟与复位

ADC250MHz、UI300MHz、主机250MHz；按各端口归属使用，跨域等待周期可变。 保持既有同步复位、顶层复位同步器及JESD无复位流水；不因排版改变极性或时延。

## 参数

| 名称 | 默认值 | 含义 |
| --- | --- | --- |
| DATA_BASE | `32'h0010_0000` | 数据区起点 |
| DATA_BYTES | `32'h7ff0_0000` | 首1MiB之外的完整DDR容量 |
| DEFAULT_SAMPLES | `32'd5000` | 默认10us |
| EXTENDED_CONFIG | `0` | 新工程使用完整模式与64位游标 |

## 接口

| 名称 | 方向 | 位宽 | 含义 |
| --- | --- | --- | --- |
| host_clk | input | `1` | PCIe AXI-Lite 时钟，主机命令及配置来源 |
| host_rstn | input | `1` | 主机域低有效同步复位 |
| start_command | input | `1` | START 单拍，锁定本次窗口参数 |
| stop_command | input | `1` | STOP 单拍，优先撤销运行请求 |
| cfg_samples_host | input | `[31:0]` | 主机样点数，busy 期间由 AXI-Lite 拒绝修改 |
| cfg_delay_host | input | `[31:0]` | 主机触发延迟，单位为 ADC 处理周期 |
| busy_host | output | `1` | 配置开始至停止排空完成期间保持高 |
| ready_host | output | `1` | DDR 邮箱就绪的主机域同步状态 |
| empty_host | output | `1` | 链路空闲且已发布数据全部被消费 |
| status_host | output | `[31:0]` | 各域状态位同步快照，位定义见 README |
| ui_clk | input | `1` | DDR FDMA 时钟，几何计算及写游标所属域 |
| ui_rstn | input | `1` | DDR 域低有效同步复位 |
| ready_ui | input | `1` | DDR 邮箱初始化完成且无邮箱通道故障 |
| idle_ui | input | `1` | ADC、FIFO 和 FDMA 全链路已经排空 |
| produced_ui | input | `[31:0]` | 已完成写应答的累计正常帧数，低32位 |
| consumed_ui | input | `[31:0]` | 主机已确认接收的累计帧数，低32位 |
| fault_status_ui | input | `[7:0]` | 溢出、缺拍、超时、环满及邮箱故障位 |
| armed_ui | input | `1` | 采集端可接受外部同步沿 |
| overrun_ui | input | `1` | 延迟或窗口内出现额外同步沿 |
| cfg_apply_ui | output | `1` | 几何稳定后单拍提交给 DDR 写入器 |
| samples_ui | output | `[31:0]` | 已提交的每窗口样点数 |
| slot_bytes_ui | output | `[31:0]` | 已提交的槽跨度；幅相每点4B，原始每点2B并对齐32B |
| slot_count_ui | output | `[31:0]` | 数据区可容纳的完整窗口数 |
| first_addr_ui | output | `[31:0]` | 本次 START 的下一帧写地址，保持累计位置 |
| last_addr_ui | output | `[31:0]` | 当前几何最后一个环槽的起始地址 |
| config_error_ui | output | `1` | 拒绝不安全或非法配置，保持到下一次 START |
| config_busy_ui | output | `1` | 配置计算、握手或退出确认尚未完成 |
| clk_adc | input | `1` | 250 MHz 样点处理时钟，每拍两个样点 |
| enable_adc | output | `1` | ADC 配置载荷已确认后才拉高的武装请求 |
| samples_adc | output | `[31:0]` | 握手送达 ADC 域的稳定窗口点数 |
| delay_adc | output | `[31:0]` | 握手送达 ADC 域的稳定延迟周期数 |
| slot_count_adc | output | `[31:0]` | 握手送达 ADC 域的稳定环容量 |
| cfg_raw_adc_host | input | `1` | 主机选择：0幅相，1原始CHA |
| raw_adc_ui | output | `1` | 已提交模式，与DDR槽几何一起生效 |
| raw_adc_adc | output | `1` | ADC握手载荷中的模式，武装前稳定 |
| session_stopped | output | `1` | 主机STOP已完成UI状态机退出 |
| session_delay | output | `[31:0]` | UI域已提交触发延迟 |
| cfg_mode_host | input | `[31:0]` | 完整模式值，0幅相/1单路RAW/2双路RAW |
| produced_total_ui | input | `[63:0]` | 会话权威产生游标 |
| consumed_total_ui | input | `[63:0]` | 会话权威消费游标 |
| mode_ui | output | `[31:0]` | 与N/D/几何同边沿提交 |
| mode_adc | output | `[ 1:0]` | ADC握手载荷中的模式 |

## 事件顺序图

事件顺序示意；跨域确认等待周期可变，精确边沿由模块行为文字及对应自检断言约束。

```wavedrom
{
  "signal": [
    {
      "name": "ui_clk",
      "wave": "p......."
    },
    {
      "name": "commit",
      "wave": "0..10..."
    },
    {
      "name": "mode_N_D_geometry",
      "wave": "=...=...",
      "data": [
        "完整旧组",
        "完整新组"
      ]
    },
    {
      "name": "cfg_apply",
      "wave": "0...10.."
    },
    {
      "name": "enable_adc",
      "wave": "0......1"
    }
  ]
}
```

## 边界与验证

- N=8、5000、251200；64位游标回卷；首末源周期错误；首末B错误；INIT迟到错误。
- 对应verification自检testbench、旧窗口及会话回归；工程BD校验和相关综合。
