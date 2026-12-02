# capture_adc_reset 模块规格

RTL：`capture_adc_reset.v`。用途：将已经在 ADC 域同步的 INIT 清理和基础复位合成为单一寄存器输出，再驱动采集逻辑及真实异步 FIFO 的复位。没有可配置参数，也不处理样点数据。

| 信号 | 方向/位宽 | 合同 |
| --- | --- | --- |
| clk_adc | 输入/1 | ADC 250 MHz，上升沿更新 |
| base_rstn_adc | 输入/1 | 来自 cap_rst_sync[2]；低有效，异步断言、源端已经同步释放 |
| clear_adc | 输入/1 | 来自 u_clear_adc 的同域寄存输出，高电平请求 INIT 清理 |
| capture_rstn_adc | 输出/1 | 低有效，配置初值为 0，直接连接内部触发器 Q |

基础复位拉低时，即使 ADC 时钟停止，输出也立即拉低。基础复位拉高后，只有 ADC 上升沿且 clear_adc 为 0 才允许输出变为 1。clear_adc 在源同步器上升沿后变化，本模块在下一 ADC 上升沿响应；基础复位的同步释放也增加一级延迟。数据处理 always 块仍使用原同步复位风格；新模块仅管理复位来源。

INIT 已经要求停止、排空、无未确认帧。会话控制器等待 ADC 清理返回确认、清理撤销以及 FIFO/管理链重新就绪，因此额外一拍不得被当作清理已经完成。不能使用本模块同步未经处理的多位数据，也不能将 clear_adc 直接接到异步外部引脚。

## 时序示例

下例中基础复位与 clear_adc 都在标记的 ADC 沿后变化，因此输出下一沿才跟随。基础复位异步拉低的情况不依赖下例时钟。

```text
ADC沿                 0 1 2 3 4 5 6 7 8
base_rstn_adc         0 1 1 1 1 1 1 1 1
clear_adc             0 0 0 1 1 1 0 0 0
capture_rstn_adc      0 0 1 1 0 0 0 1 1
```

WaveJSON 源数据如下；受管渲染依赖 wavedrom@3.6.1 缺失，未生成或宣称通过 SVG 渲染流水线。

```json
{"signal":[{"name":"clk_adc","wave":"p........"},{"name":"base_rstn_adc","wave":"01......."},{"name":"clear_adc","wave":"0..1..0.."},{"name":"capture_rstn_adc","wave":"0.1.0..1."}]}
```

验证包括时钟沿隔离、清理保持、沿间短脉冲、停钟期间基础复位、交叠清理，以及真实 FIFO 的 INIT 集成。结构验证必须链接真实 FIFO DCP，确认修复前能复现 CDC-10、修复后无严重 CDC；完整工程还必须通过综合、布局布线和最终 CDC/时序检查。规格说明本身不代表这些验证通过。
