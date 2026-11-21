# ui_FDMA 使用套件（FMC_DAQ500M / KU5P）

本目录把米联客自研的 **ui_FDMA（AXI-FAST DMA）** 做成可以直接例化的"写一块 / 读一块"模块，
并把 IP 包放到 `uisrc/03_ip/ui_FDMA`，让本工程可以像用普通 IP 一样使用它。

## 0. 先搞清楚它是什么

`ui_FDMA` **不是**存储器，它只是一个 **AXI4 主机（Master）**：你给它"地址 + 长度"，
它自己产生 AXI 的 AW/W/B/AR/R，把数据搬进/搬出内存。

所以它必须挂在一个 **AXI 从设备**上，也就是：

| 你要存到哪 | 需要什么 |
|---|---|
| 板上 DDR4 | Xilinx DDR4 MIG IP（`xilinx.com:ip:ddr4`）+ SmartConnect |
| 片上 BRAM | AXI BRAM Controller + Block Memory Generator |
| 其他 AXI 从设备 | 任何 AXI4 从口 |

本工程目前（AD9694 + JESD204B + IQ 解调）**没有 DDR4 控制器**，
要用 FDMA 存采样数据，第一步是把 DDR4 MIG 加进来（见第 3 节）。

## 1. 目录内容

```
uisrc/03_ip/ui_FDMA/          IP 包（可直接作为 IP 仓库）
    component.xml
    FDMA.xml / FDMA_rtl.xml   自定义总线 FDMA 的定义
    ui_FDMA.v                 打了"写完成等 B 响应"补丁的版本
    xgui/*.tcl                参数 GUI

uisrc/05_fdma/
    fdma_block_rw.v           驱动：把 FDMA 包装成标准 AXI-Stream（写一块/读一块）
    axi_slave_ram.v           仿真用的 AXI4 从设备模型（256bit，可综合=否）
    tb_fdma_block_rw.v        自检 testbench
    sim/                      xsim 编译输出
    README.md                 本文件
```

## 2. 跑一遍仿真（不用打开工程，30 秒）

```powershell
cd uisrc\05_fdma\sim
E:\2026.1\Vivado\bin\xvlog.bat ..\..\03_ip\ui_FDMA\ui_FDMA.v ..\fdma_block_rw.v ..\axi_slave_ram.v ..\tb_fdma_block_rw.v
E:\2026.1\Vivado\bin\xelab.bat tb_fdma_block_rw -s tb_sim
E:\2026.1\Vivado\bin\xsim.bat tb_sim -R
```

预期输出：

```
 STEP 1 : write 1000 beats to 0x00001000
 write done: AXI write beats = 1000, AW bursts = 8, WLAST = 8
 STEP 2 : read  1000 beats from 0x00001000
 read  done: AXI read beats  = 1000, AR bursts = 8, RLAST = 8
 RESULT : PASS
```

1000 拍 = 7×128 + 104，跨了 4KB 边界，所以这一遍同时验证了 burst 拆分和 4K 边界。

## 3. 把 IP 加进 Vivado 工程

### 3.1 注册 IP 仓库

```tcl
set_property ip_repo_paths [concat [get_property ip_repo_paths [current_project]] \
        [list "D:/vivado_project/H7_KU5P/uisrc/03_ip"]] [current_project]
update_ip_catalog
```

之后在 `IP Catalog` 里搜 `ui_FDMA` 就能看到（VLNV `xilinx.com:user:ui_FDMA:5.1`）。

### 3.2 准备 DDR4（本工程缺这一步）

在 Block Design 里加：

1. `DDR4 SDRAM (MIG)`，参数照抄参考工程：
   `MT40A512M16LY-075`、32 bit、单 Rank、tCK=750 ps、输入时钟 100 MHz、AXI 256 bit / 31 bit 地址；
2. `SmartConnect`（1 个 SI）或 `AXI Interconnect`，把 FDMA 的 `M_AXI` 接到 MIG 的 `C0_DDR4_S_AXI`；
3. `Processor System Reset`：`slowest_sync_clk` = MIG 的 `c0_ddr4_ui_clk`，
   `ext_reset_in` = `c0_ddr4_ui_clk_sync_rst`，`aux_reset_in` = `c0_init_calib_complete`（低有效）；
4. 把 `C0_DDR4` 接口引到顶层，接出 DDR4 管脚。

> **DDR4 管脚位置不在 MIG 生成的 XDC 里**（MIG 只给 IOSTANDARD/ODT/驱动能力），
> 所以必须把参考工程 `uisrc/04_pin/pin.xdc` 里 `C0_DDR4_*` 那 70 多行 `PACKAGE_PIN` 拷过来。
> 参考工程：`D:\BaiduNetdiskDownload\07_MLK_H7_CU06_KU5P\v24\03_demo\03_FDMA_5.1\fpga_prj`

> ⚠️ `sys_clk_p`（V24）在参考工程里写的是 `DIFF_SSTL12`，本工程写的是 `DIFF_SSTL135`。
> 同一个引脚不可能有两个电平标准，合并时按实际板卡这一组的 VCCO 定，改其中一个。

### 3.3 例化驱动

```verilog
fdma_block_rw #(
    .AXI_ADDR_W (32),
    .AXI_DATA_W (256),
    .RD_FIFO_AW (3)          // 8 拍解耦 FIFO
) u_dma (
    .clk        (ui_clk),            // 必须 = FDMA 的 M_AXI_ACLK
    .rstn       (ui_rstn),           // 必须 = FDMA 的 M_AXI_ARESETN
    .wr_start   (dma_wr_start),
    .wr_addr    (32'h0000_0000),
    .wr_beats   (16'd16384),         // 512 KB
    .wr_busy    (dma_wr_busy),
    .wr_done    (dma_wr_done),
    .s_data     (adc_packed_256b),
    .s_valid    (adc_valid),
    .s_ready    (adc_ready),
    .rd_start   (dma_rd_start),
    .rd_addr    (32'h0000_0000),
    .rd_beats   (16'd16384),
    .rd_busy    (dma_rd_busy),
    .rd_done    (dma_rd_done),
    .m_data     (dma_rdata),
    .m_valid    (dma_rvalid),
    .m_ready    (dma_rready)
    /* FDMA 用户侧 14 根线接到 ui_FDMA 的 S_FDMA 接口 */
);
```

## 4. 接口与时序

### 4.1 写一块

```
wr_start ──┐
           └────────────────────────────────────────────
wr_addr/wr_beats ──<(必须保持到 wr_busy 起来)>──────────
wr_busy  ──────────┌───────────────────────────┐────────
                   │                           │
s_valid  ──────────┼──┐  ┌──┐  ┌──┐ ... ┌──┐  │
s_ready  ──────────┼──┴──┘  └──┘  └─────┘  └──┘
wr_done  ─────────────────────────────────────────┐───
                                                  └───
```

- `wr_start` 单拍；`wr_beats` = 拍数（1~65535），总线是 256 bit，**1 拍 = 32 字节**；
- `s_valid/s_ready` 是标准 AXI-Stream：`s_ready` 高且 `s_valid` 高的那一拍算传输完成；
- 源端只要保证"数据在 `s_valid` 有效期间保持不变"即可，不需要关心 AXI。

### 4.2 读一块

- `rd_start` 单拍 → `rd_busy` 拉高 → 从 `m_valid/m_ready` 取 `rd_beats` 拍 → `rd_done`；
- 读侧内部有 8 拍 FWFT FIFO，**下游可以正常用 `m_ready <= m_valid && ...` 的写法**，
  不会像直接接 IP 那样死锁。

## 5. 这个 IP 的三个坑（驱动已经帮你绕开）

| 坑 | 现象 | 驱动的处理 |
|---|---|---|
| `wready` 由 `wvalid` 组合产生 | 用"等 ready 再发数据"的标准写法会死锁 | 驱动总是先给 `wvalid` |
| `rvalid` 由 `rready` 组合产生 | 用"等 valid 再拉 ready"的标准写法会死锁 | 驱动提前拉 `rready` + 输出 FIFO |
| v5.1 原始代码 `wbusy` 在最后一个写数据拍就落下 | 紧接着读同一地址可能读到旧数据 | IP 包里的 `ui_FDMA.v` 已打补丁：所有 `B` 响应回来才落 `wbusy` |

补充：

- 地址会被强制 32 字节对齐（低 5 位清零）；
- 单次 burst ≤ 128 拍且不跨 4KB（FDMA 内部自动拆分），所以 `wr_beats` 可以是任意值；
- `M_AXI_BUSRT_LEN` **不要设成 256**：`w_burst_len[8:0]` 会把 256 截成 0，剩余计数出错；
- 地址空间声明是 4 GB，但 MIG 只映射 2 GB，**访问 0x8000_0000 以上不会有人应答，总线会挂死**。

## 6. 接到 AD9694 / IQ 数据链上

- FDMA 是 256 bit（32 B/拍）接口，ADC 链路一般是 32/64 bit，需要一个**位宽打包器**
  （8×32 bit → 256 bit，可用移位寄存器 + 小 FIFO，或 `axis_dwidth_converter`）；
- FDMA 的吞吐 = 源端速率，它不会"帮你凑满"：AD9694 500 MSPS、16 bit I/Q ≈ 2 GB/s，
  DDR4 理论 10.66 GB/s，余量足够；但源端只有 2 GB/s 时 FDMA 的 `wvalid` 会长期为低，
  这是正常的反压，不是错误；
- 典型用法：`ADC/IQ → 打包 FIFO → FDMA 写 → DDR4（乒乓/多缓冲）→ FDMA 读 → 上位机/后续处理`。
