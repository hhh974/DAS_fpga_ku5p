# top 会话接入规格

ADC、PCIe与DDR引脚及时钟保持原合同。BD的session_request_0、session_payload_0、session_busy_0和session_response_0均在pcie_axi_clk域，与capture_session_control相连。

INIT只对采集配置、窗口写入器、邮箱管理器叠加各自域的同步clear；不复位XDMA、GT、MIG、JESD、算法或FDMA仲裁器。START还要求session_valid，管理请求与START互斥。消费64位来自会话控制器，低位继续送ADC容量判断和诊断邮箱；产生64位来自整帧提交计数。

```text
UI清理 → 同步host/ADC → 返回确认 → 撤销清理 → 重新就绪 → valid → START
```

完整顶层RTL展开检查BD接口；厂商IP接口黑盒不能当作完整实现或时序验证。数据链行为由tb_session_window中的真实XPM/FIFO与FDMA对端模型验证。

## ADC 采集复位跨域修复

`u_capture_adc_reset` 将 `cap_rst_sync[2]` 与已经在 ADC 域同步的 `session_clear_adc` 合成为一个寄存输出，保持 `capture_adc_rstn` 信号名和下游 u_fifo/u_writer 层次。基础复位保持异步拉低能力，释放及 INIT 清理响应增加一个 ADC 周期；正常数据流水线、窗口计数、START/STOP 和采样布局不变。清理完成仍由原返回确认及 FIFO/整链就绪条件决定，不能在源清理电平刚变化时立即重新采集。

```text
UI清理 → ADC四级同步 → 新增复位输出寄存 → FIFO复位/恢复 → 整链就绪 → START
基础复位低 → 输出立即低；基础复位高且clear=0 → 下一ADC沿释放
```

对应独立模块合同见 `../06_ddr4_capture/capture_adc_reset_spec.md`；真实 FIFO 集成测试使用同一个复位模块。

## 125 MS/s幅相窗口

FIR、CORDIC、JESD及glblclk保持原配置。窗口写入器内部4取1，默认FRAME_BEATS=157、SLOT_BYTES=5024、N_FRAMES=427236；环管理器默认几何一致。RAW旁路保持500 MS/s。既有XDC继续约束250 MHz；没有新时钟域。

```text
J8 → 原延迟 → N/2源周期 → 幅相N/4输出点 → 末拍补零 → 原FDMA提交
```
