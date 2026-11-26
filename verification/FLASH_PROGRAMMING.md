# 原版与修复版 bit 转 BIN 与 Flash 烧录

> 本文保留 2026-11-23 两个历史 SPI x1 版本的转换与烧录记录。后续 PCIe LED / 可选原始 CHA 版本已经使用 SPI x4，最新文件及说明见 [发布索引](../releases/README.md)；不要把本文的 SPI x1 转换参数用于最新 SPI x4 镜像。新版本同样尚无实际烧写或掉电启动验证记录。

已分别将原版 `H7_DAS_window_04f3ca1.bit` 和修复版 `H7_DAS_window_cdc_dci_20261123.bit` 转换为 BIN。转换没有重新综合、布局布线或修改输入 bit，也没有执行 Flash 擦除、烧写或断电重启测试。

## 修复版 BIN

用户要求修复版也生成 BIN，实际使用已校验的修复版 bit，通过同一个 `export_mt25qu256_spi1_bin.tcl` 转换。

| 项目 | 值 |
| --- | --- |
| 来源 bit | `_report/cdc_dci_20261123/output/H7_DAS_window_cdc_dci_20261123.bit` |
| 输出 BIN | `_report/flash_repaired_20261123/output/H7_DAS_window_cdc_dci_20261123_mt25qu256_spi1.bin` |
| 配套 PRM | BIN 同目录、同名 `.prm` |
| 配套 LTX | `_report/cdc_dci_20261123/output/H7_DAS_window_cdc_dci_20261123.ltx` |
| Flash / 接口 / 起始地址 | `mt25qu256-spi-x1_x2_x4` / SPIx1 / `0x00000000` |
| BIN 长度 / 有效镜像末地址 | 15,431,132 字节 / `0x00EB75DB` |
| BIN SHA-256 | `474440212af567101b2c0ebbecd085d0a1f09ea51abbf0205fdd8d427b544319` |

Vivado 2026.1 转换成功，0 Error / Warning / Critical Warning；解析 bit 文件头后，逐字节确认全部配置内容与 BIN 完全相同。来源 bit 的 SHA-256 仍为 `af98e3b265fe47f96d310d0d3ef8de2b40fedc4af9fe79187630e51343f20f42`。PRM 中的来源路径与地址范围也已核对，`flash_info.json` 和 `SHA256SUMS.txt` 保存在 BIN 同目录。

本文件包含已实现的 CDC/DCI 修复；修复版已有的外部 I/O 时序待确认项及风格检查边界保持，见 `CDC_DCI_IO_VALIDATION.md`。本次只验证格式转换，没有再次综合/实现，也没有上板或烧写 Flash。下面的烧录步骤适用于两版，选择同一版本的 BIN、PRM 和 LTX。

## 原版配置记录

| 项目 | 值 |
| --- | --- |
| 板载 Flash（用户提供） | MT25QU256ABA1EW9-0SIT |
| 容量与电压 | 256 Mbit = 32 MiB，1.8 V |
| Vivado Configuration Memory 器件 | `mt25qu256-spi-x1_x2_x4`，单颗 Flash |
| 原 bit 的 SPI_BUSWIDTH | 1，由 Vivado 读取 bit 确认 |
| 本次 BIN 接口 | SPIx1 |
| 加载起始地址 | `0x00000000` |
| 有效镜像末地址 | `0x00EB75DB` |
| BIN 实际长度 | 15,431,132 字节；没有填充为完整 32 MiB |
| 原 bit | `_report/bitstream_20261122/output/H7_DAS_window_04f3ca1.bit` |
| 输出 BIN | `_report/flash_20261123/output/H7_DAS_window_04f3ca1_mt25qu256_spi1.bin` |

型号规格来自 [Micron 官方器件页](https://www.micron.com/products/storage/nor-flash/serial-nor/part-catalog/part-detail/mt25qu256aba1ew9-0sit)。Vivado 2026.1 的实际器件目录确认此单颗 SPI 器件支持 Kintex UltraScale+。不要选择 Zynq 专用的 qspi 条目或需要两颗 Flash 的 x8 条目。

Flash 支持多种 SPI 位宽；现有 bit 使用 SPIx1，所以转换也使用 SPIx1。尝试 SPIx4 时 Vivado 的 `Writecfgmem 68-20` 明确拒绝位宽不匹配。若以后要加快为 SPIx4，应从相应 routed checkpoint 设置配置属性后重新导出 bit，再转 BIN；不能把当前 BIN 改名当作 SPIx4。SPI 位宽与 PCIe Gen3 x8 的 lane 数无关。

## 原版转换验证

- Vivado `write_cfgmem -format BIN -size 32 -interface SPIx1 -loadbit ...` 成功，0 Error / Warning / Critical Warning。
- 解析原 bit 的 201 字节文件头后，逐字节核对全部 15,431,132 字节配置内容与 BIN 完全相同。
- 原 bit SHA-256 保持为 `a679520f5ca627ce3e8848be5efff1f969e005914e7a6055340f7974c0a78f7d`。
- BIN SHA-256：`1ceaad933bb24a0202599fdaee0030b5165af99c78d386ae0a6a31a1017699c9`。
- BIN 同目录保留 `.prm`、`flash_info.json`、`SHA256SUMS.txt`，转换日志在上一级目录。

上述原版 BIN 仍保留原版 CDC、DCI、I/O 告警；文件转换不会带入之后的 RTL 修复。修复版文件见本页开头。

## 在 Hardware Manager 烧录

1. 板卡供电并连接 JTAG。Open Target 后确认设备为目标 KU5P。
2. 右键 FPGA → Add Configuration Memory Device，选择 **mt25qu256-spi-x1_x2_x4**。
3. Program Configuration Memory Device 中选择所需版本的 BIN，PRM 选择同目录同名 `.prm`，按地址 `0x00000000` 使用该启动镜像。
4. Address Range 选择 **Configuration File Only**；勾选 **Erase、Program、Verify**。这会替换地址零开始的现有启动镜像及其覆盖的擦除扇区。
5. 等待 Program 和 Verify 均成功。按主板手册将启动模式设为 **Master SPI**，再断电上电检查 DONE 和实际运行。尚未获得本板启动开关原理图，因此不指定开关编号或拨动方向。
6. 自动启动后如需 ILA，在 Hardware Manager 关联对应版本的 LTX：原版使用 `H7_DAS_window_04f3ca1.ltx`，修复版使用 `H7_DAS_window_cdc_dci_20261123.ltx`。LTX 保留在电脑上，不烧进 Flash。

烧录和断电启动验证分别确认 Flash 写入、配置启动。它们不能代替 DDR 校准、PCIe 枚举、AXI-Lite 读写和 C2H 数据的实际测试。步骤依据 [AMD UG908：Programming a Configuration Memory Device](https://docs.amd.com/r/2025.1-English/ug908-vivado-programming-debugging/Programming-a-Configuration-Memory-Device)。

## 重新转换

可在 Vivado Tcl Console 执行以下命令，输出使用尚不存在的新文件名；`-size` 单位为 MBytes，32 对应 256 Mbit。

```tcl
write_cfgmem -format BIN -size 32 -interface SPIx1 \
    -loadbit {up 0x00000000 D:/vivado_project/H7_KU5P/_report/bitstream_20261122/output/H7_DAS_window_04f3ca1.bit} \
    D:/vivado_project/H7_KU5P/_report/flash_20261123/output/another_original_spi1.bin
```

仓库内的 `export_mt25qu256_spi1_bin.tcl` 同时检查器件目录和输入/输出，可用 Vivado batch 的 `-source` 调用，`-tclargs` 顺序为现有 bit 路径、新 BIN 路径。脚本不连接硬件，不自动覆盖已有输出。参考 [AMD UG570：配置存储器文件生成](https://docs.amd.com/r/en-US/ug570-ultrascale-configuration/Generating-Configuration-Memory-Files)。
