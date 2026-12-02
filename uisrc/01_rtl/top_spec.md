# top 会话接入规格

ADC、PCIe与DDR引脚及时钟保持原合同。BD的session_request_0、session_payload_0、session_busy_0和session_response_0均在pcie_axi_clk域，与capture_session_control相连。

INIT只对采集配置、窗口写入器、邮箱管理器叠加各自域的同步clear；不复位XDMA、GT、MIG、JESD、算法或FDMA仲裁器。START还要求session_valid，管理请求与START互斥。消费64位来自会话控制器，低位继续送ADC容量判断和诊断邮箱；产生64位来自整帧提交计数。

```text
UI清理 → 同步host/ADC → 返回确认 → 撤销清理 → 重新就绪 → valid → START
```

完整顶层RTL展开检查BD接口；厂商IP接口黑盒不能当作完整实现或时序验证。数据链行为由tb_session_window中的真实XPM/FIFO与FDMA对端模型验证。
