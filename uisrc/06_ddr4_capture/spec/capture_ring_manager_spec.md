# capture_ring_manager 模块规格

双偏振工程合同，2026-12-05。RTL：`uisrc/06_ddr4_capture/capture_ring_manager.v`。

文本和 WaveJSON 合同稿；SVG 渲染门禁未完成，不作为原生技能规格发布通过证据。

## 行为与时序

- 双路CAP1协议7，单路RAW5、幅相6；flags.bit15为写错误。
- 写错误阻止新邮箱事务及失败初始化ready；已发事务仍完成。SESSION_MODE消费仍由会话提供，禁止DDR ACK轮询。

## 时钟与复位

ADC250MHz、UI300MHz、主机250MHz；按各端口归属使用，跨域等待周期可变。 保持既有同步复位、顶层复位同步器及JESD无复位流水；不因排版改变极性或时延。

## 参数

| 名称 | 默认值 | 含义 |
| --- | --- | --- |
| BLOCK_BYTES | `1048576` | 一个数据块的字节数 |
| BLOCK_COUNT | `2047` | 环形数据槽数量 |
| POLL_CYCLES | `30000` | 两次 ACK 读取之间的空闲计数周期 |
| TIMEOUT_CYCLES | `300000` | 读写各自连续无进展的周期上限 |
| SESSION_MODE | `0` | 完整消费位置由会话控制器提供 |
| WINDOW_MODE | `0` | 窗口模式使用动态几何和协议号2 |

## 接口

| 名称 | 方向 | 位宽 | 含义 |
| --- | --- | --- | --- |
| clk | input | `1` | FDMA UI 域时钟 |
| rstn | input | `1` | 低有效同步复位 |
| produced_blocks | input | `[ 31:0]` | DDR 已提交的累计正常块数 |
| capture_active | input | `1` | 采集端正在接收一个数据块 |
| capture_idle | input | `1` | 采集写入链已经排空 |
| capture_faults | input | `[  3:0]` | 采集故障位，保留现有状态包布局 |
| command_sequence | input | `[ 15:0]` | 主机命令累计序号，写入状态高位 |
| consumed_blocks | output | `[ 31:0]` | 合法 ACK 确认的累计消费游标 |
| ready | output | `1` | ACK 初始化完成且无邮箱故障 |
| ack_error | output | `1` | ACK 魔数、版本或消费范围错误 |
| read_timeout | output | `1` | ACK 读事务无进展超时 |
| write_timeout | output | `1` | 邮箱写事务无进展超时 |
| meta_waddr | output | `[ 31:0]` | ACK 地址 0x00 或状态地址 0x20 |
| meta_wareq | output | `1` | 持续写请求，等待 busy 接单 |
| meta_wdata | output | `[255:0]` | 一个完整邮箱数据拍 |
| meta_wvalid | output | `1` | 本拍元数据有效 |
| meta_wbusy | input | `1` | 元数据写事务进行中 |
| meta_wready | input | `1` | 本拍元数据被接收 |
| fdma_raddr | output | `[ 31:0]` | ACK 邮箱字节地址 |
| fdma_rareq | output | `1` | 等待接单时保持读请求 |
| fdma_rsize | output | `[ 15:0]` | 固定读取一拍 |
| fdma_rready | output | `1` | 当前状态允许接收 ACK 数据 |
| fdma_rbusy | input | `1` | FDMA 读事务进行中 |
| fdma_rdata | input | `[255:0]` | 当前读出的 ACK 数据 |
| fdma_rvalid | input | `1` | 当前读数据有效 |
| window_slot_bytes | input | `[31:0]` | 当前窗口字节数 |
| window_slot_count | input | `[31:0]` | 当前环可容纳的完整窗口数 |
| window_flags | input | `[4:0]` | flags[14:10]：armed/overrun/config_error/config_busy/raw_adc |
| session_consumed | input | `[31:0]` | 会话控制器验证后的消费低位 |
| session_pause | input | `1` | 初始化期间停止发布新邮箱事务 |
| mailbox_idle | output | `1` | 已承诺的邮箱事务全部结束 |
| raw_xy_mode | input | `1` | 双路RAW发布协议号7 |
| write_error | input | `1` | 任意DDR写应答错误，禁止新邮箱事务 |

## 事件顺序图

事件顺序示意；跨域确认等待周期可变，精确边沿由模块行为文字及对应自检断言约束。

```wavedrom
{
  "signal": [
    {
      "name": "clock",
      "wave": "p......."
    },
    {
      "name": "request",
      "wave": "01.0...."
    },
    {
      "name": "busy",
      "wave": "0.1...0."
    },
    {
      "name": "transfer",
      "wave": "0..1.0.."
    },
    {
      "name": "response_error",
      "wave": "0....1.."
    },
    {
      "name": "published_P",
      "wave": "=.......",
      "data": [
        "故障事务不发布"
      ]
    }
  ]
}
```

## 边界与验证

- N=8、5000、251200；64位游标回卷；首末源周期错误；首末B错误；INIT迟到错误。
- 对应verification自检testbench、旧窗口及会话回归；工程BD校验和相关综合。
