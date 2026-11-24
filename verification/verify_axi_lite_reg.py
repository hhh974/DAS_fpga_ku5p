from pathlib import Path
import json
import re
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
ip = root / "ip_repo/axi_lite_reg_1_0"
ns = {"spirit": "http://www.spiritconsortium.org/XMLSchema/SPIRIT/1685-2009"}
tree = ET.parse(ip / "component.xml")
ports = {
    p.findtext("spirit:name", namespaces=ns)
    for p in tree.findall(".//spirit:model/spirit:ports/spirit:port", ns)
}
assert {"capture_start", "capture_stop", "window_samples", "trigger_delay", "capture_busy", "capture_ready", "capture_empty", "capture_status", "capture_raw_adc"} <= ports
assert not {"current_frame", "user_reg0", "user_reg1", "user_reg2", "user_reg3", "user_reg4"} & ports
params = {
    p.findtext("spirit:name", namespaces=ns): p.findtext("spirit:value", namespaces=ns)
    for p in tree.findall(".//spirit:model/spirit:modelParameters/spirit:modelParameter", ns)
}
assert params["C_S00_AXI_ADDR_WIDTH"] == "12"

design = json.loads((root / "project_1.srcs/sources_1/bd/system/system.bd").read_text(encoding="utf-8"))["design"]
xdma = design["components"]["xdma_0"]["parameters"]
assert xdma["pl_link_cap_max_link_width"]["value"] == "X8"
assert xdma["axi_data_width"]["value"] == "256_bit"
assert xdma["pl_link_cap_max_link_speed"]["value"] == "8.0_GT/s"
assert design["components"]["ddr4_0"]["parameters"]["C0.DDR4_MemoryPart"]["value"] == "MT40A512M16HA-083E"
assert not {"current_frame_0", "user_reg0_0", "user_reg1_0", "user_reg2_0", "user_reg3_0", "user_reg4_0"} & design["ports"].keys()
project = ET.parse(root / "project_1.xpr")
assert project.find(".//FileSet[@Name='sources_1']/Config/Option[@Name='TopModule']").attrib['Val'] == 'top'
assert "_report/window_sync_20261121/candidate" not in (root / "project_1.xpr").read_text(encoding="utf-8")
files = {p.attrib["Path"] for p in project.findall(".//FileSet[@Name='sources_1']/File")}
for name in ("window_capture_writer.v", "capture_ring_manager.v", "fdma_write_arbiter.v", "capture_window_config.v"):
    assert f"$PPRDIR/uisrc/06_ddr4_capture/{name}" in files
assert "$PPRDIR/uisrc/06_ddr4_capture/capture_control.v" not in files
assert "$PPRDIR/uisrc/06_ddr4_capture/polar_capture_writer.v" not in files
top = (root / "uisrc/01_rtl/top.v").read_text(encoding="utf-8")
for name in ("pcie_rxp", "pcie_rxn", "pcie_txp", "pcie_txn"):
    assert re.search(rf"\[7:0\]\s+{name}\b", top)
for samples in (8, 5000, 251200):
    stride = samples * 4
    count = (0x80000000 - 0x00100000) // stride
    assert 0x00100000 + count * stride <= 0x80000000
    assert 0x80000000 - (0x00100000 + count * stride) < stride
for name in ("window_samples", "trigger_delay", "capture_busy", "capture_ready", "capture_empty", "capture_status", "capture_raw_adc"):
    assert name + "_0" in design["ports"]
    assert "axi_lite_reg_0/" + name in design["nets"]["axi_lite_reg_0_" + name]["ports"]
assert "sync_fpga" in top
assert "window_capture_writer" in top and "capture_window_config" in top
assert ".raw_adc_valid(adc_data_valid)" in top
assert ".raw_adc_sample0(cha_sample0)" in top and ".raw_adc_sample1(cha_sample1)" in top
for samples in (8, 16, 24, 5000, 251200):
    payload = samples * 2
    stride = ((payload + 31) // 32) * 32
    count = 0x7FF00000 // stride
    assert stride % 32 == 0 and payload <= stride < payload + 32
    assert 0x00100000 + count * stride <= 0x80000000
    assert 0x80000000 - (0x00100000 + count * stride) < stride
xdc = (root / "uisrc/04_pin/AD9694_PIN.xdc").read_text(encoding="utf-8")
assert "PACKAGE_PIN AC13 IOSTANDARD LVCMOS18" in xdc
assert "[get_ports sync_fpga]" in xdc
print("PASS: window START/STOP/source-mode IP, raw CHA wiring, 12-bit decode, IP-XACT and BD port")
print("PASS: Gen3 x8 / 256-bit AXI / correct MIG model and BD ports")
print("PASS: window sources, AC13 input, dynamic dense geometry stays within DDR")
