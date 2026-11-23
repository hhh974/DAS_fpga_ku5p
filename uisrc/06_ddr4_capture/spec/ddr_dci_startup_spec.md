# ddr_dci_startup 模块规范

## 目的与接口

在 DDR4 使用 Bank 65 配置复用引脚时，配置结束后重新启动 DCI 校准。等待原语报告锁定，再释放 MIG 的高有效 `sys_rst`。

| 端口 | 方向/位宽 | 时钟域 | 约定 |
| --- | --- | --- | --- |
| `clk_ref` | 输入/1 | 板载 100 MHz | 配置结束后持续运行；不可接尚在复位中的 MIG UI 时钟 |
| `mig_reset` | 输出/1 | clk_ref | 高有效，连接顶层 `ddr_sys_reset` 和 BD `sysrst_n`；BD 端口虽然以 `_n` 结尾，实际极性为 ACTIVE_HIGH |

无参数、外部复位和数据握手。依赖器件 `DCIRESET` 原语及 FPGA 配置初值。

## 上电与周期行为

1. `reset_count=0`、`reset_dci=1`、`locked_sync=0`。前 32 个参考时钟上升沿后撤销 DCI 复位。100 MHz 下保持约 320 ns，最短不少于 310 ns，高于原语模型要求的 100 ns。
2. 计数器在 31 饱和，只产生一次启动复位，不周期性影响 DDR。
3. `LOCKED` 经带 ASYNC_REG 和 SHREG_EXTRACT 属性的三级触发器同步。DCI 仍在复位时同步器保持零。
4. `mig_reset = reset_dci || !locked_sync[2]`。锁定稳定通过三级同步后才开始 MIG 初始化；真实 DDR 校准完成仍以 `ddr4_calib` 为准。
5. 后续 LOCKED 撤销也经三级传播重新拉高 MIG 复位；本模块不自行重新脉冲 DCIRESET。板钟丢失时不能保证这一同步反馈及时生效。

不改变 DDR4 型号、数据宽度、时钟和采集数据格式。

## CDC 与时序图

只对 DCIRESET/LOCKED 至 `locked_sync[0]/D` 豁免异步路径；同步器后两级正常计时。不使用 MIG 时钟，避免复位和时钟互相等待。

简化时序：`配置完成 → 32 个参考上升沿 → DCI 复位撤销 → LOCKED → 三级同步 → MIG 复位撤销 → DDR 校准`。

WaveJSON：[ddr_dci_startup_startup.json5](waveforms/ddr_dci_startup_startup.json5)。这是合同示意，DCI 锁定等待被压缩，不代表测得的锁定时间。当前指定的 WaveDrom 渲染依赖缺失，未生成新的 SVG。

## 验证

`verification/tb_ddr_dci_startup.v` 使用 Vivado 2026.1 的真实 UNISIM DCIRESET 模型，检查启动脉宽、锁定同步、稳定运行无重复复位，以及强制 LOCKED 丢失/恢复。综合后检查 DCIRESET 及同步触发器保留；实现后检查 DCIRST-1。仿真和实现不能代替板上 DDR 校准观察。

参考：AMD UG571 的 DCI 配置复用引脚要求、UG974 的 DCIRESET 说明。RTL：`../ddr_dci_startup.v`。
