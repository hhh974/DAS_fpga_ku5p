"""独立回读双偏振实现报告和 BIT/LTX，输出可追溯校验清单。"""
import argparse
import hashlib
import json
from pathlib import Path
import re


def read_text(path):
    return path.read_text(encoding="utf-8-sig", errors="replace")


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def verify_physical(report):
    """Check completed physical reports independently of artifact generation."""
    root = Path(__file__).resolve().parents[1]
    source_manifest = json.loads(read_text(report / "source_after_cdc_fix.json"))
    for item in source_manifest["files"]:
        actual = hashlib.sha256((root / item["path"]).read_bytes().replace(b"\r\n", b"\n")).hexdigest()
        require(actual == item["sha256_lf"], "Source changed since build snapshot: " + item["path"])
    timing = read_text(report / "post_route_timing.rpt")
    match = re.search(r"WNS\(ns\).*?\n.*?\n([^\n]+)", timing)
    require(match is not None, "Missing timing summary")
    values = match.group(1).split()
    names = ("wns_ns", "tns_ns", "setup_failing", "setup_total", "whs_ns", "ths_ns",
             "hold_failing", "hold_total", "wpws_ns", "tpws_ns", "pulse_failing", "pulse_total")
    require(len(values) == len(names), "Unexpected timing summary columns")
    metrics = dict(zip(names, map(float, values)))
    require(all(metrics[key] >= 0 for key in ("wns_ns", "whs_ns", "wpws_ns")), str(metrics))
    require(all(metrics[key] == 0 for key in ("setup_failing", "hold_failing", "pulse_failing")), str(metrics))
    require("All user specified timing constraints are met." in timing, "Timing is not met")
    coverage_text = read_text(report / "post_route_check_timing.rpt")
    coverage = {name: int(count) for name, count in re.findall(
        r"^\d+\. checking ([a-z_]+) \((\d+)\)", coverage_text, re.M)}
    for name in ("no_clock", "constant_clock", "pulse_width_clock", "unconstrained_internal_endpoints",
                 "multiple_clock", "generated_clocks", "loops", "partial_input_delay",
                 "partial_output_delay", "latch_loops"):
        require(coverage.get(name) == 0, f"Timing coverage: {name}={coverage.get(name)}")
    # Preserve the explicitly documented board-interface limitations, but reject any new ones.
    expected_ports = {
        "no_input_delay": {"jesd_sysref_p", "pcie_perst_n", "sync_fpga"},
        "no_output_delay": {"AD9694_SYNC1_P", "AD9694_SYNC2_P", "ddr4_rtl_0_reset_n",
                            "LMK04828_SPI_RESET", "led_pcie_link", "led_pcie_reset_released",
                            "AD9694_SPI_SCLK", "LMK04828_SPI_CLK"},
    }
    for name, next_name in (("no_input_delay", "no_output_delay"), ("no_output_delay", "multiple_clock")):
        section = coverage_text.rsplit("checking " + name, 1)[1].split("checking " + next_name, 1)[0]
        ports = set(re.findall(r"^[A-Za-z_][A-Za-z0-9_\[\]]*$", section, re.M))
        require(coverage.get(name) == len(expected_ports[name]) and ports == expected_ports[name],
                f"Unexpected board timing coverage change: {name}={ports}")
    require(not read_text(report / "post_route_blackboxes.txt").strip(), "Unresolved blackboxes")
    cdc = [{"rule": rule, "severity": severity, "count": int(count)} for rule, severity, count in
           re.findall(r"^(CDC-\d+)\s+(Info|Warning|Critical)\s+(\d+)\s",
                      read_text(report / "post_route_cdc.rpt"), re.M)]
    require(cdc and not any(row["severity"] == "Critical" and row["count"] for row in cdc), "Critical CDC")
    drc = read_text(report / "post_route_drc.rpt")
    require(not re.search(r"\|\s*(Error|Critical Warning)\s*\|", drc), "Blocking DRC")
    require("Fully Routed" in drc, "DRC report is not from routed design")
    methodology = read_text(report / "post_route_methodology.rpt")
    require(not re.search(r"\|\s*(Error|Critical Warning)\s*\|", methodology), "Blocking methodology check")
    watchdog_text = read_text(report / "post_route_pcie_watchdog_audit.txt")
    require("ENDPOINT_COUNT=19" in watchdog_text, "Missing PCIe watchdog audit")
    watchdog = re.findall(r"^(max|min) ENDPOINT=(\S+) SLACK=(-?[0-9.]+)$", watchdog_text, re.M)
    require(all(len({pin for kind, pin, slack in watchdog if kind == check}) == 19
                for check in ("max", "min")), "Incomplete PCIe watchdog endpoint coverage")
    require(all(float(slack) >= 0 for kind, pin, slack in watchdog), "PCIe watchdog timing violation")
    skew = read_text(report / "post_route_bus_skew.rpt")
    skew_slacks = [float(value) for value in re.findall(r"Slack \(MET\)\s*:\s*(-?[0-9.]+)ns", skew)]
    require("VIOLATED" not in skew and skew_slacks and min(skew_slacks) >= 0, "Bus skew is not met")
    clock_routes = read_text(report / "post_route_clock_net_audit.txt").splitlines()
    require(clock_routes and all(line.rsplit("=", 1)[1] in {"ROUTED", "INTRASITE", "NOLOADS"}
                                for line in clock_routes), "Incomplete global clock route")
    return {"timing": metrics, "timing_coverage": coverage, "cdc": cdc,
            "minimum_bus_skew_slack_ns": min(skew_slacks),
            "global_clock_nets_checked": len(clock_routes),
            "pcie_watchdog_endpoints_checked": 19,
            "pcie_watchdog_minimum_setup_slack_ns": min(float(slack) for kind, pin, slack in watchdog if kind == "max"),
            "pcie_watchdog_minimum_hold_slack_ns": min(float(slack) for kind, pin, slack in watchdog if kind == "min"),
            "source_base_commit": source_manifest["source_base_commit"],
            "hardware_source_files_checked": len(source_manifest["files"]),
            "board_timing_limitations": {name: sorted(ports) for name, ports in expected_ports.items()}}


def verify_bitgen_recovery(report, payload, bit_hash):
    """Accept only the recorded completed-bitgen/nonreturn case with vendor readback."""
    root = Path(__file__).resolve().parents[1]
    observation_path = report / "bitgen_nonreturn_observation.json"
    observation = json.loads(read_text(observation_path))
    require(observation["status"] == "bitgen_complete_command_did_not_return" and
            observation["exclusive_file_open_succeeded"] and
            not observation["normal_build_marker_exists"] and
            observation["seconds_since_bit_write"] >= 600 and
            observation["bit_sha256"] == bit_hash, "Unproven bitgen nonreturn recovery")
    export_log_path = report / "build_export_retry1.log"
    export_log = read_text(export_log_path)
    require("INFO: [Vivado 12-1842] Bitgen Completed Successfully." in export_log and
            not re.search(r"^(ERROR:|CRITICAL WARNING:|BUILD_FAILED:)", export_log, re.M),
            "Bitgen did not report a clean completed artifact")
    export_exit = json.loads(read_text(report / "build_export_retry1_exit.json"))["exit_code"]
    require(export_exit == -1, "Unexpected recorded termination status")
    vendor_log_path = report / "build_validate_bit.log"
    vendor_log = read_text(vendor_log_path)
    vendor_exit = json.loads(read_text(report / "build_validate_bit_exit.json"))["exit_code"]
    require(vendor_exit == 0 and "PASS vendor BIT read and SPIx4 configuration payload conversion" in vendor_log and
            not re.search(r"^(ERROR:|CRITICAL WARNING:|BUILD_FAILED:)", vendor_log, re.M),
            "Independent vendor BIT readback failed")
    bin_path = report / "output/H7_DAS_RAW_XY_20261205_recheck.bin"
    require(bin_path.read_bytes() == payload, "Vendor-converted payload differs from BIT")
    seal_path = report / "resume_export_inputs.json"
    seal = json.loads(read_text(seal_path))
    for item in seal["inputs"]:
        require(hashlib.sha256((root / item["path"]).read_bytes()).hexdigest() == item["sha256"],
                "Changed physical evidence or routed checkpoint: " + item["path"])
    require(verify_physical(report) == seal["physical_checks"], "Physical recovery evidence changed")
    return {"mode": "vendor_validated_after_bitgen_nonreturn", "native_export_normal_exit": False,
            "export_process_exit_code": export_exit, "independent_vendor_exit_code": vendor_exit,
            "payload_bytes_compared": len(payload),
            "evidence": [{"name": path.relative_to(report).as_posix(),
                          "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
                         for path in (observation_path, export_log_path, vendor_log_path, bin_path, seal_path)]}


def verify(report, recover_completed_bitgen=False):
    output = report / "output"
    native_complete = (output / "BUILD_COMPLETE.ok").is_file()
    recovery_path = output / "ARTIFACT_RECOVERY.json"
    require(native_complete or recover_completed_bitgen or recovery_path.is_file(), "Vivado export is incomplete")
    physical = verify_physical(report)

    bit_path = output / "H7_DAS_RAW_XY_20261205.bit"
    ltx_path = bit_path.with_suffix(".ltx")
    blob = bit_path.read_bytes()
    offset = 2 + int.from_bytes(blob[:2], "big")
    require(int.from_bytes(blob[offset:offset + 2], "big") == 1, "Invalid BIT header")
    offset += 2
    header = {}
    while True:
        require(offset < len(blob), "Truncated BIT header")
        key = chr(blob[offset])
        offset += 1
        length_bytes = 4 if key == "e" else 2
        length = int.from_bytes(blob[offset:offset + length_bytes], "big")
        offset += length_bytes
        if key == "e":
            require(length > 0 and offset + length == len(blob), "BIT payload length mismatch")
            break
        require(key in "abcd", f"Unexpected BIT header key: {key}")
        header[key] = blob[offset:offset + length].rstrip(b"\0").decode("ascii")
        offset += length
    require(header.get("b") == "xcku5p-ffvb676-2-i", "Wrong BIT device")
    ltx = json.loads(read_text(ltx_path))
    cores = {core["name"]: core for group in ltx["ltx_root"]["ltx_data"]
             for core in group.get("debug_cores", [])}
    expected = {}
    for block in read_text(output / "debug_cores.txt").split("CORE=")[1:]:
        lines = block.splitlines()
        expected[lines[0]] = dict(line.split("=", 1) for line in lines[1:] if "=" in line)
    require(set(cores) == set(expected), "LTX core inventory mismatch")
    for name, properties in expected.items():
        require(properties.get("NAME") == name and re.fullmatch(r"[0-9A-Fa-f]{32}", properties.get("UUID", "")),
                f"Incomplete routed debug-core identity: {name}")
        if properties.get("UUID", "").strip("0"):
            require(cores[name]["uuid"].lower() == properties["UUID"].lower(), f"LTX UUID mismatch: {name}")
    require(all(cores.get(name, {}).get("type") == "ILA_V3" for name in ("ila_data", "u_ila_ddr4")), "Expected ILA missing")
    require({pin["portIndex"] for pin in cores["u_ila_ddr4"]["pins"]} == {0, 1, 2, 3}, "New FIFO/error probe missing")
    probe3 = {(pin["leftIndex"], pin["rightIndex"], net["name"])
              for pin in cores["u_ila_ddr4"]["pins"] if pin["portIndex"] == 3
              for net in pin.get("nets", [])}
    require({(0, 9, "fifo_highwater_ui"), (10, 10, "st_write_error"),
             (11, 11, "write_error_ui")} <= probe3, "Wrong FIFO/error probe bit mapping")
    adc_probes = {(pin["portIndex"], pin["leftIndex"], pin["rightIndex"], net["name"])
                  for pin in cores["ila_data"]["pins"] for net in pin.get("nets", [])}
    require({(index, 0, 13, name) for index, name in enumerate(
        ("cha_sample0", "cha_sample1", "chb_sample0", "chb_sample1"))} <= adc_probes,
        "Wrong X/Y ADC observation probes")
    properties = read_text(output / "design_properties.txt")
    require("BITSTREAM.CONFIG.SPI_BUSWIDTH=4" in properties and "CONFIG_MODE=SPIx4" in properties,
            "Configuration mode differs from board contract")
    require(all(item in properties for item in ("CFGBVS=GND", "CONFIG_VOLTAGE=1.8",
            "BITSTREAM.CONFIG.CONFIGRATE=31.9", "BITSTREAM.CONFIG.SPI_FALL_EDGE=YES")), "Wrong board configuration")
    require(re.search(r"BITSTREAM.GENERAL.COMPRESS=(1|TRUE)\b", properties), "Uncompressed configuration")
    files = [bit_path, ltx_path]
    records = [{"name": path.name, "bytes": path.stat().st_size,
                "sha256": hashlib.sha256(path.read_bytes()).hexdigest()} for path in files]
    if native_complete:
        completion = {"mode": "native_export_returned", "native_export_normal_exit": True}
    else:
        completion = verify_bitgen_recovery(report, blob[offset:offset + length], records[0]["sha256"])
        if recover_completed_bitgen:
            recovery_path.write_text(json.dumps(completion, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
        else:
            require(json.loads(read_text(recovery_path)) == completion, "Recovery certificate mismatch")
    evidence = {"status": "PASS routed timing, coverage, CDC, DRC, skew, BIT and LTX checks",
                "report_directory": str(report), "part": header["b"], "bit_header": header,
                "bit_payload_bytes": length, "files": records, "artifact_completion": completion, **physical,
                "hardware_verified": False, "native_style_gates_all_passed": False}
    (output / "build_info.json").write_text(json.dumps(evidence, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
    (output / "SHA256SUMS.txt").write_text("".join(f"{item['sha256']}  {item['name']}\n" for item in records), encoding="ascii")
    return evidence


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path, help="Completed build report directory")
    parser.add_argument("--physical-only", action="store_true", help="Check completed reports before BIT/LTX exist")
    parser.add_argument("--recover-completed-bitgen", action="store_true",
                        help="Validate the recorded bitgen-nonreturn case using sealed physical evidence and independent vendor readback")
    args = parser.parse_args()
    require(not (args.physical_only and args.recover_completed_bitgen), "Choose one validation mode")
    if args.physical_only:
        result = verify_physical(args.report.resolve())
        print(json.dumps({"status": "PASS physical reports and frozen sources", **result}, indent=2))
    else:
        result = verify(args.report.resolve(), args.recover_completed_bitgen)
        print(json.dumps({"status": result["status"], "timing": result["timing"], "files": result["files"],
                          "artifact_completion": result["artifact_completion"]}, indent=2))
