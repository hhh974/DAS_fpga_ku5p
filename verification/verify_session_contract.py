"""检查会话接口元数据、工程引用及配套上位机源码一致性。"""
from pathlib import Path
from hashlib import sha256
import json
import xml.etree.ElementTree as ET

root=Path(__file__).resolve().parents[1]
ns={'s':'http://www.spiritconsortium.org/XMLSchema/SPIRIT/1685-2009'}
core=ET.parse(root/'ip_repo/axi_lite_reg_1_0/component.xml')
ports={p.findtext('s:name',namespaces=ns):p for p in core.findall('.//s:model/s:ports/s:port',ns)}
bd=json.loads((root/'project_1.srcs/sources_1/bd/system/system.bd').read_text(encoding='utf8'))['design']
for name,direction,width in [('session_request','out',1),('session_payload','out',232),('session_busy','in',1),('session_response','in',640)]:
    port=ports[name]
    assert port.findtext('s:wire/s:direction',namespaces=ns)==direction
    vector=port.find('s:wire/s:vector',ns)
    if width>1:assert int(vector.findtext('s:left',namespaces=ns))-int(vector.findtext('s:right',namespaces=ns))+1==width
    assert name+'_0' in bd['ports']
    assert any('axi_lite_reg_0/'+name in net['ports'] and name+'_0' in net['ports'] for net in bd['nets'].values())
xpr=ET.parse(root/'project_1.xpr')
assert xpr.find(".//File[@Path='$PPRDIR/uisrc/06_ddr4_capture/capture_session_control.v']") is not None
top=(root/'uisrc/01_rtl/top.v').read_text(encoding='utf8')
assert '.SESSION_MODE(1)' in top and '.valid_host(session_valid)' in top
assert '.capture_ready_0      (capture_ready_pcie && session_valid)' in top
live=Path('D:/vivado_project/H7_CaptureControl')
snapshot=root/'host/H7_CaptureControl'
count=0
for p in snapshot.rglob('*'):
    if p.is_file() and p.suffix in {'.cpp','.h','.ps1','.pro'}:
        counterpart=live/p.relative_to(snapshot)
        assert counterpart.is_file(),str(counterpart)
        assert sha256(p.read_bytes()).digest()==sha256(counterpart.read_bytes()).digest(),str(p)
        count+=1
print(f'PASS: four IP/BD session ports, active XPR/top wiring, {count} matching Qt source/build files')
