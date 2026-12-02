"""核对配置后的厂商网表，区分 JESD 通用64位端口与实际32位有效数据。"""
from pathlib import Path
import hashlib
import json
import re

report = Path(__file__).resolve().parent
build = Path('D:/vbuild/H7_20261203_cdc')
phy_path = build / 'project_1.gen/sources_1/ip/jesd204b_phy_rx/jesd204b_phy_rx_sim_netlist.v'
core_path = build / 'project_1.gen/sources_1/ip/jesd204c_0/jesd204c_0_sim_netlist.v'
phy = phy_path.read_text()
core = core_path.read_text()
checks = []
for lane in range(4):
    # 外层和内部包装模块均有同名端口，保留出现次数并比较其位索引集合。
    bits = [int(value) for value in re.findall(
        r'assign gt' + str(lane) + r'_rxdata\[(\d+)\] = \\<const0>', phy)]
    assert sorted(set(bits)) == list(range(32, 64)), (lane, bits)
    connections = [line for line in core.splitlines()
                   if f'.gt{lane}_rxdata(' in line and f'gt{lane}_rxdata[31:0]' in line]
    assert any(line.count("1'b0") == 32 for line in connections), (lane, connections)
    checks.append({'lane': lane, 'phy_upper_32_constant_zero': True,
                   'constant_assignments_seen': len(bits), 'core_consumes_lower_32': True})
result = {'status': 'PASS static configured generated-netlist width audit',
          'lanes': checks, 'hardware_jesd_link_tested': False,
          'sources': [{'path': str(path), 'sha256': hashlib.sha256(path.read_bytes()).hexdigest()}
                      for path in (phy_path, core_path)]}
(report / 'jesd_width_audit.json').write_text(json.dumps(result, indent=2)+'\n', encoding='utf8')
print(json.dumps(result, indent=2))
