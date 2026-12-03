# 发布文件索引

## 最新已记录构建

[125 MS/s 幅相 / 会话接口 2 / SPI x4](polar_125m_spi4_20261203/README.md)。包含复位 CDC 修复、配套 BIT/LTX/BIN、Qt 上位机和上板说明。完整构建、时序与文件校验通过，尚未上板；旧主机/旧镜像不能混用。

## 历史版本

| 版本 | 原始目录 | 区别 |
| --- | --- | --- |
| 幅相窗口原版 | `_report/bitstream_20261122/output/` | 旧实现；配套 SPI x1 BIN 在 `_report/flash_20261123/output/` |
| CDC/DCI 修复版 | `_report/cdc_dci_20261123/output/` | 不含后续可选原始 CHA、PCIe 状态灯；配套 SPI x1 BIN 在 `_report/flash_repaired_20261123/output/` |
| PCIe LED / raw CHA / SPI x4 | `_report/bitstream_pcie_led_20261124/output/` | 历史原始 CHA 版本，不含新会话接口与 125 MS/s 幅相；仅使用其历史配套文件 |

历史 SPI x1 说明见 [Flash 编程记录](../verification/FLASH_PROGRAMMING.md)。不要混用不同版本的 BIT、LTX、BIN 或 PRM。

## 保存策略

Git 管理发布入口、来源提交、构建记录和 SHA-256 清单。本分支另纳入 `polar_125m_spi4_20261203/board_files/` 中的配套 BIT、LTX、SPIx4 BIN，以及 `host_files/` 中的 Windows x64 上位机和完整运行库 ZIP，均有校验表，克隆或下载本分支 ZIP 即可取得。`artifacts/` 仍仅存本机完整发布包，不纳入 Git；原始大文件和报告保留在 `_report`。

完整上板包副本与原包处于同一工程/磁盘。交付或换机时应另行保存 DCP 和原始完整证据；这些内容不随 Git 克隆下载。上位机运行包已随本分支提供，完整解压后保留所有运行库及插件目录。
