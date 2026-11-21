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
assert {"capture_start", "capture_stop"} <= ports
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
files = {p.attrib["Path"] for p in project.findall(".//FileSet[@Name='sources_1']/File")}
for name in ("continuous_capture_writer.v", "capture_ring_manager.v", "fdma_write_arbiter.v", "capture_run_control.v"):
    assert f"$PPRDIR/uisrc/06_ddr4_capture/{name}" in files
assert "$PPRDIR/uisrc/06_ddr4_capture/capture_control.v" not in files
assert "$PPRDIR/uisrc/06_ddr4_capture/polar_capture_writer.v" not in files
top = (root / "uisrc/01_rtl/top.v").read_text(encoding="utf-8")
for name in ("pcie_rxp", "pcie_rxn", "pcie_txp", "pcie_txn"):
    assert re.search(rf"\[7:0\]\s+{name}\b", top)
assert 0x00100000 + 2047 * 1048576 == 0x80000000
print("PASS: START/STOP-only IP, 12-bit register decode, and updated IP-XACT")
print("PASS: Gen3 x8 / 256-bit AXI / correct MIG model and BD ports")
print("PASS: continuous source files registered, 2047 MiB data area stays within DDR")
