# 发布文件索引

## 最新已记录构建

[双偏振 RAW / 会话接口 3 / SPI x4](raw_xy_20261205/README.md)。包含完整综合、实现、时序检查后导出的配套 BIT/LTX、源码哈希清单和原始报告。尚未上板；需要 V3 客户端，本包没有新版 Qt 可执行程序。

## 历史版本

[125 MS/s 幅相 / 会话接口 2 / SPI x4](polar_125m_spi4_20261203/README.md) 包含该版本的 BIT/LTX/BIN、Qt 上位机和上板说明。其完整构建、时序与文件校验通过，尚未上板；不能与双偏振 V3 固件混用。

| 版本 | 原始目录 | 区别 |
| --- | --- | --- |
| 幅相窗口原版 | `_report/bitstream_20261122/output/` | 旧实现；配套 SPI x1 BIN 在 `_report/flash_20261123/output/` |
| CDC/DCI 修复版 | `_report/cdc_dci_20261123/output/` | 不含后续可选原始 CHA、PCIe 状态灯；配套 SPI x1 BIN 在 `_report/flash_repaired_20261123/output/` |
| PCIe LED / raw CHA / SPI x4 | `_report/bitstream_pcie_led_20261124/output/` | 历史原始 CHA 版本，不含新会话接口与 125 MS/s 幅相；仅使用其历史配套文件 |

历史 SPI x1 说明见 [Flash 编程记录](../verification/FLASH_PROGRAMMING.md)。不要混用不同版本的 BIT、LTX、BIN 或 PRM。

## 保存策略

Git 管理发布入口、来源提交、构建记录和 SHA-256 清单。`raw_xy_20261205/` 包含双偏振 BIT/LTX 和压缩验证报告；`polar_125m_spi4_20261203/` 保留历史 BIT/LTX/BIN 和 V2 Windows 上位机，均有校验表。克隆或下载本分支 ZIP 即可取得。DCP 等大型中间文件仍仅保存在本机 `_report` / `artifacts`，不纳入 Git。

完整上板包副本与原包处于同一工程/磁盘。交付或换机时应另行保存 DCP 和原始完整证据；这些内容不随 Git 克隆下载。上位机运行包已随本分支提供，完整解压后保留所有运行库及插件目录。
