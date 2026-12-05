# fdma_frame_wr 模块规格

双偏振工程合同，2026-12-05。RTL：`uisrc/06_ddr4_capture/fdma_frame_wr.v`。

文本和 WaveJSON 合同稿；SVG 渲染门禁未完成，不作为原生技能规格发布通过证据。

## 行为与时序

- 未发事务故障主动丢弃FIFO；已发请求保持至busy；已接单先真实残拍，再锁定补零送足承诺长度。
- 仅valid且ready推进拍数；全部B收齐且无源故障、超时、锁存或当拍B错误才推进P和槽地址。

## 时钟与复位

ADC250MHz、UI300MHz、主机250MHz；按各端口归属使用，跨域等待周期可变。 保持既有同步复位、顶层复位同步器及JESD无复位流水；不因排版改变极性或时延。

## 参数

| 名称 | 默认值 | 含义 |
| --- | --- | --- |
| N_FRAMES | `1024` | 环形数据槽数量 |
| FRAME_BASE | `32'h0100_0000` | 首个数据槽的字节地址 |
| FRAME_BEATS | `6400` | 复位后的每块 256 bit 拍数 |
| STALL_CYCLES | `333250` | 在途连续无进展周期上限 |
| RUNTIME_CONFIG | `0` | 非零时允许空闲提交块长度 |
| SLOT_BYTES | `FRAME_BEATS * 32` | 相邻数据槽的固定字节跨度 |
| RUNTIME_GEOMETRY | `0` | 非零时配置紧密槽地址和跨度 |

## 接口

| 名称 | 方向 | 位宽 | 含义 |
| --- | --- | --- | --- |
| clk | input | `1` | FDMA UI 域时钟 |
| rstn | input | `1` | 低有效同步复位 |
| source_fault | input | `1` | 源缺拍或溢出；故障块不得发布 |
| cfg_apply | input | `1` | FIFO 排空且写端空闲时提交配置 |
| cfg_frame_beats | input | `[ 15:0]` | 新块长度，单位为 256 bit 拍 |
| fifo_dout | input | `[255:0]` | 当前队首数据 |
| fifo_empty | input | `1` | FIFO 为空或尚未退出复位 |
| fifo_rd_en | output | `1` | 当前实际数据拍已被 FDMA 接收 |
| frame_wr_cnt | output | `[ 31:0]` | 已完成且允许主机消费的累计块数 |
| write_timeout | output | `1` | 无进展超时，锁存到复位 |
| state_debug | output | `[  1:0]` | 0 等块、1 等接单、2 送数、3 等应答 |
| fdma_waddr | output | `[ 31:0]` | 当前槽起始字节地址，事务期间保持 |
| fdma_wareq | output | `1` | 等待 FDMA 接单的持续请求 |
| fdma_wsize | output | `[ 15:0]` | 本块总拍数 |
| fdma_wbusy | input | `1` | 在途标志，拉低表示写应答收齐 |
| fdma_wdata | output | `[255:0]` | 当前真实数据或故障补零数据 |
| fdma_wvalid | output | `1` | 当前发送拍有效 |
| fdma_wready | input | `1` | FDMA 本拍接受数据 |
| cfg_slot_bytes | input | `[31:0]` | 新槽跨度，等于有效帧字节数 |
| cfg_last_addr | input | `[31:0]` | 新环最后一槽起始地址 |
| cfg_start_addr | input | `[31:0]` | 按累计帧序号计算的下一槽地址 |
| produced_total | output | `[63:0]` | 完整累计已提交帧数 |
| fdma_werror | input | `1` | 当前事务出现非OKAY写应答 |
| write_error | output | `1` | 错误锁存到采集复位 |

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
