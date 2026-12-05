"""外部同步窗口的本地 xsim 回归。只编译和仿真，不生成 bitstream。

例：python verification/run_window_checks.py --vivado E:/2026.1/Vivado
需要已生成的真实 fifo_256x512 仿真网表，可用 --fifo-netlist 指定。
默认输出到被 Git 忽略的 _report/window_checks，所有阶段保留独立日志。
"""
from __future__ import annotations

import argparse
from pathlib import Path
import subprocess
import sys


def run(command: list[str], directory: Path, label: str, require_pass: bool = False) -> str:
    """命令失败、仿真 fatal 或缺少 PASS 均使回归失败。"""
    log = directory / (label + ".log")
    with log.open("w", encoding="utf-8") as output:
        result = subprocess.run(command, cwd=directory, stdout=output,
                                stderr=subprocess.STDOUT, timeout=900)
    text = log.read_text(encoding="utf-8", errors="replace")
    failed = result.returncode != 0 or "ERROR:" in text or "Fatal:" in text
    if require_pass:
        failed |= "PASS" not in text or "FAIL" in text or "TIMEOUT" in text
    if failed:
        raise RuntimeError(f"{label} failed: {log}\n{text[-6000:]}")
    print(f"PASS {label}: {log}", flush=True)
    return text


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--vivado", type=Path, default=Path("E:/2026.1/Vivado"))
    parser.add_argument("--fifo-netlist", type=Path)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--suite", choices=("all", "window", "regressions"), default="all")
    parser.add_argument("--case", default="all", help="只重跑指定testbench；默认执行所选suite")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    output = (args.output or root / "_report/window_checks").resolve()
    vivado = args.vivado.resolve()
    fifo = (args.fifo_netlist or root / "project_1.gen/sources_1/ip/fifo_256x512/fifo_256x512_sim_netlist.v").resolve()
    if not fifo.is_file():
        raise FileNotFoundError(f"真实 FIFO 网表不存在，请生成后通过 --fifo-netlist 指定：{fifo}")
    tools = {name: str(vivado / "bin" / (name + ".bat")) for name in ("xvlog", "xelab")}
    capture = root / "uisrc/06_ddr4_capture"
    xpm = vivado / "data/ip/xpm/xpm_cdc/hdl/xpm_cdc.sv"
    glbl = vivado / "data/verilog/src/glbl.v"
    slave = root / "ip_repo/axi_lite_reg_1_0/hdl/axi_lite_reg_slave_lite_v1_0_S00_AXI.v"
    cases: dict[str, list[Path]] = {}
    if args.suite in ("all", "window"):
        cases["tb_window_capture"] = [slave, *[capture / (name + ".v") for name in (
            "capture_window_config", "window_capture_writer", "fdma_frame_wr",
            "capture_ring_manager", "fdma_write_arbiter")], fifo, glbl,
            root / "verification/tb_window_capture.v"]
    if args.suite in ("all", "regressions"):
        cases["tb_ddr_dci_startup"] = [capture / "ddr_dci_startup.v", root / "verification/tb_ddr_dci_startup.v"]
        cases["tb_clk_freq_meter_cdc"] = [capture / "clk_freq_meter.v", root / "verification/tb_clk_freq_meter_cdc.v"]
        cases["tb_spi_output_timing"] = [root / "uisrc/01_rtl/ui_spi_tx.v", root / "verification/tb_spi_output_timing.v"]
        cases["tb_window_config"] = [capture / "capture_window_config.v", root / "verification/tb_window_config.v", glbl]
        cases["tb_axi_lite_reg"] = [slave, root / "ip_repo/axi_lite_reg_1_0/hdl/axi_lite_reg.v",
                                     root / "verification/tb_axi_lite_reg.sv"]
        cases["tb_fdma_window_boundary"] = [root / "uisrc/03_ip/ui_FDMA/ui_FDMA.v",
            root / "uisrc/05_fdma/fdma_block_rw.v", root / "uisrc/05_fdma/axi_slave_ram.v",
            root / "verification/tb_fdma_window_boundary.v"]
        cases["tb_continuous_ring"] = [*[capture / (name + ".v") for name in (
            "capture_run_control", "continuous_capture_writer", "fdma_frame_wr",
            "capture_ring_manager", "fdma_write_arbiter")], fifo, glbl,
            root / "verification/tb_continuous_ring.sv"]
    if args.case != "all" and args.case not in cases:
        parser.error("--case is not present in the selected --suite: " + args.case)
    for top, sources in cases.items():
        if args.case not in ("all", top):
            continue
        if fifo in sources and fifo.parent.name == "sim":
            sources += [fifo.parent.parent / "hdl/fifo_generator_v13_2_vl_sim_rfs.v",
                        fifo.parent.parent / "simulation/fifo_generator_vlog_beh.v"]
        directory = output / top
        directory.mkdir(parents=True, exist_ok=True)
        run([tools["xvlog"], "--sv", str(xpm), *map(str, sources)], directory, "compile")
        globals_ = ["glbl"] if glbl in sources else []
        run([tools["xelab"], top, *globals_, "-s", top + "_standalone", "--standalone",
             "--mt", "off", "-L", "unisims_ver", "-L", "unimacro_ver"], directory, "elaborate")
        # 模式0检查数据与尾拍；1..8覆盖两种模式故障，9检查被丢弃的最后源周期。
        modes = range(10) if top == "tb_window_capture" else [None]
        for mode in modes:
            label = "simulate" if mode is None else f"simulate_mode_{mode}"
            if mode is not None:
                (directory / "window_test_mode.mem").write_text(f"{mode:08x}\n", encoding="ascii")
            text = run([str(directory / "axsim.bat")], directory, label, require_pass=True)
            if mode is not None and f"mode={mode}" not in text:
                raise RuntimeError(f"未执行所要求的故障模式 {mode}")
    for script in ("verify_axi_lite_reg.py", "window_capture_model.py"):
        subprocess.run([sys.executable, "-X", "utf8", str(root / "verification" / script)],
                       cwd=root, check=True)


if __name__ == "__main__":
    main()
