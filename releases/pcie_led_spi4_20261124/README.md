# PCIe LED / 可选原始 CHA / SPI x4

- 源码提交：`3b3f295103dc2ea1babd7a6f06182456eb1cc01d`。
- 器件：`xcku5p-ffvb676-2-i`；Vivado 2026.1。
- BIT 文件头日期：2026-11-25；目录标识保留构建任务日期 2026-11-24。
- 本版包含默认 CHA 幅相、可选原始 CHA 和 PCIe link/PERST 指示灯。
- Flash 配置为 SPI x4；不是早期 SPI x1 版本。

## 上板包

[打开本机上板压缩包](artifacts/H7_DAS_pcie_led_20261124_spi4_board_files.zip)。解压后根据包内 `BOARD_TEST_README.txt` 选择 `output/` 下的配套文件。包内含 BIT、LTX、BIN、PRM、校验清单及实现报告，不含较大的 routed DCP。

包 SHA-256：

```text
c6d8521dcb6a5c82d136da4b22537d4144b93e2357ce12a97785b82a47f634c7
```

若仅克隆 Git，此包不会自动出现。完整原件位于 [原始输出目录](../../_report/bitstream_pcie_led_20261124/output/)。DCP 保持原位置，避免破坏历史依赖。

## 清单与证据

- [manifest.json](manifest.json)：6 项文件的位置、长度、SHA-256 和来源信息；其中 5 项指向原始输出，1 项为此处的包副本。
- [SHA256SUMS.txt](SHA256SUMS.txt)：所有路径均相对工程根目录。
- [原构建记录](../../verification/PCIE_LED_SPI4_BUILD_20261124.txt)：综合、实现、文件导出及其验证边界。
- [原构建统计](../../verification/PCIE_LED_SPI4_BUILD_20261124.json)。

2026-11-26 整理重新校验了文件哈希和压缩包内容。没有重新综合、实现、烧写 Flash 或执行上板测试；该版本的 `hardware_verified` 仍为 `false`。
