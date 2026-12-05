# fdma_write_arbiter 模块规格

双偏振工程合同，2026-12-05。RTL：`uisrc/06_ddr4_capture/fdma_write_arbiter.v`。

文本和 WaveJSON 合同稿；SVG 渲染门禁未完成，不作为原生技能规格发布通过证据。

## 行为与时序

- 保留NONE/DATA/META及元数据优先、事务不抢占。
- busy/ready/error只回当前拥有者；接单前屏蔽上一笔错误，接单后覆盖到busy下降释放边沿。

## 时钟与复位

ADC250MHz、UI300MHz、主机250MHz；按各端口归属使用，跨域等待周期可变。 保持既有同步复位、顶层复位同步器及JESD无复位流水；不因排版改变极性或时延。

## 参数

| 名称 | 默认值 | 含义 |
| --- | --- | --- |

## 接口

| 名称 | 方向 | 位宽 | 含义 |
| --- | --- | --- | --- |
| clk | input | `1` | FDMA UI 域时钟 |
| rstn | input | `1` | 低有效同步复位 |
| data_waddr | input | `[ 31:0]` | 数据块起始字节地址 |
| data_wsize | input | `[ 15:0]` | 数据块长度，单位为 256 bit 拍 |
| data_wareq | input | `1` | 数据块写请求，等待授权和 FDMA 接单 |
| data_wdata | input | `[255:0]` | 数据块当前发送拍 |
| data_wvalid | input | `1` | 数据块当前拍有效 |
| data_wbusy | output | `1` | 仅数据通道拥有端口时回传 busy |
| data_wready | output | `1` | FDMA 接受当前数据块拍的许可，未授权时拉低 |
| meta_waddr | input | `[ 31:0]` | ACK 初始化或状态邮箱字节地址 |
| meta_wareq | input | `1` | 元数据请求；无主时优先于数据块 |
| meta_wdata | input | `[255:0]` | 元数据邮箱的一拍内容 |
| meta_wvalid | input | `1` | 元数据当前拍有效 |
| meta_wbusy | output | `1` | 仅元数据拥有端口时回传 busy |
| meta_wready | output | `1` | 元数据一拍载荷被接收的许可，等待授权时无效 |
| fdma_waddr | output | `[ 31:0]` | 当前拥有者提供的写地址 |
| fdma_wsize | output | `[ 15:0]` | 数据块长度或元数据固定一拍 |
| fdma_wareq | output | `1` | 当前获授权通道的写请求 |
| fdma_wdata | output | `[255:0]` | 当前获授权通道的数据总线 |
| fdma_wvalid | output | `1` | 当前获授权通道的数据有效 |
| fdma_wbusy | input | `1` | 共享写事务进行中 |
| fdma_wready | input | `1` | 共享写数据接收许可 |
| fdma_werror | input | `1` | 共享事务写应答错误 |
| data_werror | output | `1` | 数据拥有者的错误反馈 |
| meta_werror | output | `1` | 元数据拥有者的错误反馈 |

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
