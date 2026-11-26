# 发布文件索引

## 最新已记录构建

[PCIe LED / 可选原始 CHA / SPI x4](pcie_led_spi4_20261124/README.md)。发布标识沿用 2026-11-24，BIT 头实际日期为 2026-11-25。该版本已记录完整构建及文件校验通过，尚未上板验证。

## 历史版本

| 版本 | 原始目录 | 区别 |
| --- | --- | --- |
| 幅相窗口原版 | `_report/bitstream_20261122/output/` | 旧实现；配套 SPI x1 BIN 在 `_report/flash_20261123/output/` |
| CDC/DCI 修复版 | `_report/cdc_dci_20261123/output/` | 不含后续可选原始 CHA、PCIe 状态灯；配套 SPI x1 BIN 在 `_report/flash_repaired_20261123/output/` |
| PCIe LED / raw CHA / SPI x4 | `_report/bitstream_pcie_led_20261124/output/` | 最新已记录构建，使用其配套 BIT、LTX、BIN、PRM |

历史 SPI x1 说明见 [Flash 编程记录](../verification/FLASH_PROGRAMMING.md)。不要混用不同版本的 BIT、LTX、BIN 或 PRM。

## 保存策略

Git 管理发布入口、来源提交、构建记录和 SHA-256 清单。`artifacts/` 仅存本机发布包，不纳入 Git；原始大文件和报告保留在 `_report`，不改变已有脚本依赖。

最新包副本与原包处于同一工程/磁盘，只是方便查找，不属于独立灾备。交付或换机时应单独保存发布包，以及需要保留的 DCP 和原始证据。仅克隆 Git 仓库不包含这些二进制成果。
