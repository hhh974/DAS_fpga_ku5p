# jesd_rx_unpack 模块规格

双偏振工程合同，2026-12-05。RTL：`uisrc/01_rtl/jesd_rx_unpack.v`。

文本和 WaveJSON 合同稿；SVG 渲染门禁未完成，不作为原生技能规格发布通过证据。

## 行为与时序

- 字节交换和取高14位共两级；数据与valid流水不变。
- 错误提前rx_tdata一拍，另用三级寄存与最终样点对齐；每个时钟推进，包括valid=0。

## 时钟与复位

ADC250MHz、UI300MHz、主机250MHz；按各端口归属使用，跨域等待周期可变。 保持既有同步复位、顶层复位同步器及JESD无复位流水；不因排版改变极性或时延。

## 参数

| 名称 | 默认值 | 含义 |
| --- | --- | --- |

## 接口

| 名称 | 方向 | 位宽 | 含义 |
| --- | --- | --- | --- |
| I_clk | input | `1` | glblclk，250 MHz |
| I_rx_tdata | input | `[ 127: 0]` | 2 x 64bit link |
| I_rx_tvalid | input | `1` | 只用于产生 O_data_valid，不参与数据通路 |
| O_data_valid | output | `1` | 与样点同延迟（2 拍） |
| O_cha_s0 | output | `[ 13: 0]` | O_cha_s0 |
| O_cha_s1 | output | `[ 13: 0]` | O_cha_s1 |
| O_chb_s0 | output | `[ 13: 0]` | O_chb_s0 |
| O_chb_s1 | output | `[ 13: 0]` | O_chb_s1 |
| O_chc_s0 | output | `[ 13: 0]` | O_chc_s0 |
| O_chc_s1 | output | `[ 13: 0]` | O_chc_s1 |
| O_chd_s0 | output | `[ 13: 0]` | O_chd_s0 |
| O_chd_s1 | output | `[ 13: 0]` | O_chd_s1 |
| I_frame_error | input | `[ 15: 0]` | PG242字节错误比对应rx_tdata早一拍 |
| O_sample_error | output | `[ 15: 0]` | 与两级解包输出样点同拍 |

## 事件顺序图

事件顺序示意；跨域确认等待周期可变，精确边沿由模块行为文字及对应自检断言约束。

```wavedrom
{
  "signal": [
    {
      "name": "I_clk",
      "wave": "p......."
    },
    {
      "name": "I_frame_error",
      "wave": "010....."
    },
    {
      "name": "rx_data_error_tag",
      "wave": "0.10...."
    },
    {
      "name": "O_sample_error",
      "wave": "0...10.."
    },
    {
      "name": "output_sample_tag",
      "wave": "0...10.."
    }
  ]
}
```

## 边界与验证

- N=8、5000、251200；64位游标回卷；首末源周期错误；首末B错误；INIT迟到错误。
- 对应verification自检testbench、旧窗口及会话回归；工程BD校验和相关综合。
