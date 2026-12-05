# window_capture_writer 模块规格

双偏振工程合同，2026-12-05。RTL：`uisrc/06_ddr4_capture/window_capture_writer.v`。

文本和 WaveJSON 合同稿；SVG 渲染门禁未完成，不作为原生技能规格发布通过证据。

## 行为与时序

- 模式2每拍输入X0/Y0/X1/Y1，四个ADC时钟打一拍；低位早样点，14位补码符号扩展16位。
- 窗口源N每路500MS/s，帧4N字节、N/8拍；源valid及JESD错误逐周期检查，首末周期也阻止坏帧发布。
- 环满在J8检测沿判断；通过后延迟到期才预留。STOP取消延迟，已经开始则完成或故障排空。
- 实际9位FIFO计数加full得到0..512观测，排除复位full；高水位完整握手跨UI，INIT先暂停并等待握手结束。
- UI 域写超时与写应答错误分别经过两级 ADC 同步器，再在 ADC 域合并；首级 D 输入由源域寄存器直接驱动，正常数据通路和两级故障同步延迟不变。

下图只示意写应答错误这一支；写超时使用独立、同结构的两级同步器。
异步事件落在哪个 ADC 边沿被接受取决于相位，图中没有固定 UI 到 ADC 的绝对周期数。

```wavedrom
{"signal":[{"name":"clk_adc","wave":"p......."},{"name":"st_write_error","wave":"0.1....."},{"name":"error_sync_first","wave":"0..1...."},{"name":"error_sync_second","wave":"0...1..."},{"name":"timeout_sync_second","wave":"0......."},{"name":"capture_fault_adc","wave":"0...1..."},{"name":"take_sample_pair_adc","wave":"1...0..."}]}
```

## 时钟与复位

ADC250MHz、UI300MHz、主机250MHz；按各端口归属使用，跨域等待周期可变。 保持既有同步复位、顶层复位同步器及JESD无复位流水；不因排版改变极性或时延。

## 参数

| 名称 | 默认值 | 含义 |
| --- | --- | --- |
| FRAME_BEATS | `157` | 默认10us幅相窗口的256 bit拍数 |
| SLOT_BYTES | `5024` | 默认1250点幅相，末拍补齐32字节 |
| N_FRAMES | `427236` | 默认幅相布局的环形数据槽数量 |
| FRAME_BASE | `32'h0010_0000` | 第一个数据槽的字节地址 |
| STALL_CYCLES | `333250` | 写事务连续无进展周期上限 |

## 接口

| 名称 | 方向 | 位宽 | 含义 |
| --- | --- | --- | --- |
| clk_adc | input | `1` | 相邻两个幅相样点的处理时钟 |
| rstn_adc | input | `1` | ADC 域低有效同步复位 |
| enable | input | `1` | 武装电平；撤销后完成已开始的窗口 |
| sync_fpga | input | `1` | J8 异步同步脉冲，识别上升沿 |
| cfg_samples_adc | input | `[31:0]` | 当前运行固定的窗口样点数 |
| cfg_delay_adc | input | `[31:0]` | 同步沿之后增加的4ns延迟周期数 |
| cfg_slot_count_adc | input | `[31:0]` | 当前紧密环容量 |
| valid | input | `1` | 本拍相邻两个幅相样点同时有效 |
| mag0 | input | `[ 15:0]` | 第一路幅度 |
| ph0 | input | `[ 15:0]` | 第一路相位 |
| mag1 | input | `[ 15:0]` | 第二路幅度 |
| ph1 | input | `[ 15:0]` | 第二路相位 |
| ui_clk | input | `1` | FIFO 读端及 FDMA 写入时钟 |
| ui_rstn | input | `1` | UI 域低有效同步复位 |
| cfg_apply_ui | input | `1` | 排空后提交写端运行时几何 |
| cfg_samples_ui | input | `[31:0]` | 窗口样点数，按8点对齐 |
| cfg_slot_bytes_ui | input | `[31:0]` | 一个窗口的字节数 |
| cfg_first_addr_ui | input | `[31:0]` | 累计帧游标所对应的下一个写地址 |
| cfg_last_addr_ui | input | `[31:0]` | 当前环最后一槽的起始地址 |
| consumed_blocks_ui | input | `[ 31:0]` | 主机已消费块数，允许一次前进多个块 |
| fdma_waddr | output | `[ 31:0]` | 当前环形槽起始字节地址 |
| fdma_wareq | output | `1` | 持续请求，等待 busy 接单 |
| fdma_wsize | output | `[ 15:0]` | 本块长度，单位为 256 bit 拍 |
| fdma_wbusy | input | `1` | 写事务在途，拉低表示应答结束 |
| fdma_wdata | output | `[255:0]` | 当前发送数据拍 |
| fdma_wvalid | output | `1` | 当前拍有效，与 ready 同高才传输 |
| fdma_wready | input | `1` | FDMA 本拍接受数据 |
| st_frame_wr_cnt | output | `[ 31:0]` | 已写完并允许发布的累计块数 |
| st_fifo_overflow | output | `1` | FIFO 溢出故障，锁存后同步到 UI 域 |
| st_sample_gap | output | `1` | 块内源样点缺拍故障，锁存到复位 |
| st_capture_active | output | `1` | ADC 块采集进行中，同步到 UI 域 |
| st_write_timeout | output | `1` | 底层写事务无进展超时 |
| st_ring_full | output | `1` | 环满锁存，需显式停启并已有空槽才能恢复 |
| st_idle | output | `1` | 整链连续四个 UI 周期确认空闲 |
| st_armed | output | `1` | 当前可以接受新的外部同步沿 |
| st_trigger_overrun | output | `1` | 窗口/延迟阶段出现额外同步沿 |
| st_writer_state | output | `[  1:0]` | 底层写入状态，保留原有调试编码 |
| cfg_raw_adc_adc | input | `1` | START握手提交的模式，整个采集段保持 |
| raw_adc_valid | input | `1` | JESD解包后的有效标志，与原始样点同拍 |
| raw_adc_sample0 | input | `[ 13:0]` | CHA较早的14位补码样点 |
| raw_adc_sample1 | input | `[ 13:0]` | CHA紧随其后的14位补码样点 |
| session_pause | input | `1` | 停止消费游标的新跨域发送 |
| cursor_idle | output | `1` | 上一次消费握手已完整结束 |
| produced_total | output | `[63:0]` | 完整提交计数 |
| cfg_raw_xy_adc | input | `1` | 双偏振交织模式，覆盖单路选择 |
| raw_adc_y_sample0 | input | `[13:0]` | CHB较早样点 |
| raw_adc_y_sample1 | input | `[13:0]` | CHB紧随样点 |
| raw_adc_error | input | `[ 7:0]` | 与CHA/CHB解包对齐的字节错误 |
| fdma_werror | input | `1` | 当前数据事务写应答错误 |
| st_write_error | output | `1` | 写应答错误锁存 |
| st_fifo_highwater | output | `[ 9:0]` | UI域最近一次握手冻结的高水位 |

## 事件顺序图

事件顺序示意；跨域确认等待周期可变，精确边沿由模块行为文字及对应自检断言约束。

```wavedrom
{
  "signal": [
    {
      "name": "clk_adc",
      "wave": "p......."
    },
    {
      "name": "capture",
      "wave": "01...0.."
    },
    {
      "name": "pair",
      "wave": "x====xxx",
      "data": [
        "X0 Y0 X1 Y1",
        "X2 Y2 X3 Y3",
        "X4 Y4 X5 Y5",
        "X6 Y6 X7 Y7"
      ]
    },
    {
      "name": "packed_pending",
      "wave": "0....10."
    },
    {
      "name": "fifo_accept",
      "wave": "0.....10"
    }
  ]
}
```

## 边界与验证

- N=8、5000、251200；64位游标回卷；首末源周期错误；首末B错误；INIT迟到错误。
- 对应verification自检testbench、旧窗口及会话回归；工程BD校验和相关综合。
