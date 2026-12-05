"""双偏振独立xsim回归：真实XPM/FIFO、FDMA和故障注入；不访问硬件。"""
from pathlib import Path
import argparse
import subprocess


def execute(command, directory, label, simulation=False):
    """日志保留原始输出，非零退出和缺少PASS都按失败处理。"""
    path = directory / (label + ".log")
    with path.open("w", encoding="utf8") as stream:
        result = subprocess.run(command, cwd=directory, stdout=stream,
                                stderr=subprocess.STDOUT, timeout=900)
    output = path.read_text(encoding="utf8", errors="replace")
    if result.returncode or "ERROR:" in output or "Fatal:" in output or (
            simulation and ("PASS" not in output or "FAIL" in output)):
        raise RuntimeError(f"{path}\n{output[-6000:]}")
    print(f"PASS {directory.name}/{label}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--vivado", type=Path, default=Path("E:/2026.1/Vivado"))
    parser.add_argument("--fifo-netlist", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--case", default="all")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    capture = root / "uisrc/06_ddr4_capture"
    vendor = args.vivado.resolve()
    glbl = vendor / "data/verilog/src/glbl.v"
    fifo = args.fifo_netlist or root / "project_1.gen/sources_1/ip/fifo_256x512/fifo_256x512_sim_netlist.v"
    cases = {
        "tb_jesd_error_alignment": [root / "uisrc/01_rtl/jesd_rx_unpack.v"],
        "tb_fdma_response_error": [root / "uisrc/03_ip/ui_FDMA/ui_FDMA.v",
            root / "uisrc/05_fdma/axi_slave_ram.v", capture / "fdma_frame_wr.v",
            capture / "fdma_write_arbiter.v"],
        "tb_capture_session": [capture / "capture_session_control.v"],
        "tb_config_xy": [capture / "capture_window_config.v"],
        "tb_raw_xy_capture": [capture / (name + ".v") for name in (
            "capture_window_config", "window_capture_writer", "fdma_frame_wr",
            "capture_ring_manager", "fdma_write_arbiter")] + [fifo,
            root / "ip_repo/axi_lite_reg_1_0/hdl/axi_lite_reg_slave_lite_v1_0_S00_AXI.v"],
    }
    if args.case != "all" and args.case not in cases:
        parser.error("unknown --case: " + args.case)
    for top, sources in cases.items():
        if args.case not in ("all", top):
            continue
        directory = args.output.resolve() / top
        directory.mkdir(parents=True, exist_ok=True)
        if fifo in sources and fifo.parent.name == "sim":
            sources += [fifo.parent.parent / "hdl/fifo_generator_v13_2_vl_sim_rfs.v",
                        fifo.parent.parent / "simulation/fifo_generator_vlog_beh.v"]
        sources += [vendor / "data/ip/xpm/xpm_cdc/hdl/xpm_cdc.sv", glbl,
                    root / "verification" / (top + ".v")]
        if any(not item.is_file() for item in sources):
            raise FileNotFoundError([str(item) for item in sources if not item.is_file()])
        execute([str(vendor / "bin/xvlog.bat"), "--sv", *map(str, sources)], directory, "compile")
        execute([str(vendor / "bin/xelab.bat"), top, "glbl", "-s", top + "_sim",
                 "--standalone", "--mt", "off", "-L", "unisims_ver", "-L", "unimacro_ver"],
                directory, "elaborate")
        for mode in range(6) if top == "tb_raw_xy_capture" else [None]:
            if mode is not None:
                (directory / "raw_xy_test_mode.mem").write_text(f"{mode:08x}\n", encoding="ascii")
            execute([str(directory / "axsim.bat")], directory,
                    "simulate" if mode is None else f"simulate_{mode}", simulation=True)


if __name__ == "__main__":
    main()
