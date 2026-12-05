# capture_session_control 模块规格

双偏振工程合同，2026-12-05。RTL：`uisrc/06_ddr4_capture/capture_session_control.v`。

文本和 WaveJSON 合同稿；SVG 渲染门禁未完成，不作为原生技能规格发布通过证据。

## 行为与时序

- 冻结28字896位响应，版本3；word17完整模式，word20..27编码/布局。
- INIT检查停止排空与P=C，暂停消费/统计握手和邮箱，在clear前复核故障并连续确认四UI拍。
- clear前失败保留旧ID/P/C，clear后失败保持无效且不发布新ID。源故障停止排空后允许ACK可信前缀；写错误/超时/邮箱故障返回7。

## 时钟与复位

ADC250MHz、UI300MHz、主机250MHz；按各端口归属使用，跨域等待周期可变。 保持既有同步复位、顶层复位同步器及JESD无复位流水；不因排版改变极性或时延。

## 参数

| 名称 | 默认值 | 含义 |
| --- | --- | --- |
| TIMEOUT_CYCLES | `1000000` |  |
| EXTENDED_CONFIG | `0` | 新工程从完整已提交模式生成快照 |

## 接口

| 名称 | 方向 | 位宽 | 含义 |
| --- | --- | --- | --- |
| host_clk | input | `1` | PCIe AXI-Lite时钟 |
| host_rstn | input | `1` | PCIe域同步复位 |
| request | input | `1` | 寄存器提交单拍 |
| request_payload | input | `[231:0]` | seq/op/ACK64/token128 |
| busy | output | `1` | 请求完整往返尚未结束 |
| response | output | `[895:0]` | 同拍冻结的28字返回寄存器 |
| ui_clk | input | `1` | DDR UI时钟 |
| ui_rstn | input | `1` | DDR UI同步复位 |
| adc_clk | input | `1` | ADC处理时钟 |
| stopped | input | `1` | 配置状态机已完成STOP |
| capture_idle | input | `1` | 采样、FIFO和数据写入全部排空 |
| cursor_idle | input | `1` | 消费位置CDC完整握手已结束 |
| mailbox_idle | input | `1` | 元数据在途事务已结束 |
| ring_ready | input | `1` | 邮箱初始化已完成 |
| produced | input | `[63:0]` | 完整权威产生计数 |
| flags | input | `[31:0]` | 与DDR状态邮箱一致 |
| samples | input | `[31:0]` | 已提交的窗口点数 |
| delay_cycles | input | `[31:0]` | 已提交的延迟 |
| stride | input | `[31:0]` | DDR帧跨度 |
| slots | input | `[31:0]` | 当前完整槽数 |
| consumed | output | `[63:0]` | 完整权威消费计数 |
| valid_host | output | `1` | 主机域会话有效标志 |
| pause_ui | output | `1` | 禁止新增管理事务以等待排空 |
| clear_ui | output | `1` | 仅采集管理域清理保持电平 |
| clear_host | output | `1` | 主机域采集配置清理 |
| clear_adc | output | `1` | ADC域采集管理清理 |
| data_mode | input | `[31:0]` | 唯一提交边沿生效的模式 |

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
      "name": "pause",
      "wave": "01......"
    },
    {
      "name": "mailbox_idle",
      "wave": "0...1..."
    },
    {
      "name": "late_write_error",
      "wave": "0...1..."
    },
    {
      "name": "clear",
      "wave": "0......."
    },
    {
      "name": "old_session_id",
      "wave": "=.......",
      "data": [
        "保持"
      ]
    }
  ]
}
```

## 边界与验证

- N=8、5000、251200；64位游标回卷；首末源周期错误；首末B错误；INIT迟到错误。
- 对应verification自检testbench、旧窗口及会话回归；工程BD校验和相关综合。
