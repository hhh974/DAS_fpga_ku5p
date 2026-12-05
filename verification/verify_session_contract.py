"""检查会话接口元数据和工程引用；历史Qt源码比较须显式选择。"""
from pathlib import Path
from hashlib import sha256
import json
import xml.etree.ElementTree as ET
import argparse

parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--compare-live-host',action='store_true',help='检查外部Qt目录与历史镜像是否一致；不证明V3兼容性')
args=parser.parse_args()

root=Path(__file__).resolve().parents[1]
ns={'s':'http://www.spiritconsortium.org/XMLSchema/SPIRIT/1685-2009'}
core=ET.parse(root/'ip_repo/axi_lite_reg_1_0/component.xml')
ports={p.findtext('s:name',namespaces=ns):p for p in core.findall('.//s:model/s:ports/s:port',ns)}
bd=json.loads((root/'project_1.srcs/sources_1/bd/system/system.bd').read_text(encoding='utf8'))['design']
for name,direction,width in [('session_request','out',1),('session_payload','out',232),('session_busy','in',1),('session_response','in',896),('capture_data_mode','out',32)]:
    port=ports[name]
    assert port.findtext('s:wire/s:direction',namespaces=ns)==direction
    vector=port.find('s:wire/s:vector',ns)
    if width>1:assert int(vector.findtext('s:left',namespaces=ns))-int(vector.findtext('s:right',namespaces=ns))+1==width
    assert name+'_0' in bd['ports']
    boundary=bd['ports'][name+'_0']
    assert boundary['direction']==('O' if direction=='out' else 'I')
    assert int(boundary.get('left',0))-int(boundary.get('right',0))+1==width
    assert any('axi_lite_reg_0/'+name in net['ports'] and name+'_0' in net['ports'] for net in bd['nets'].values())
fdma_core=ET.parse(root/'uisrc/03_ip/ui_FDMA/component.xml')
fdma_ports={p.findtext('s:name',namespaces=ns):p for p in fdma_core.findall('.//s:model/s:ports/s:port',ns)}
assert fdma_ports['O_fdma_werror'].findtext('s:wire/s:direction',namespaces=ns)=='out'
assert bd['ports']['O_fdma_werror_0']['direction']=='O'
assert any(set(('ui_FDMA_0/O_fdma_werror','O_fdma_werror_0')).issubset(net['ports']) for net in bd['nets'].values())
assert bd['components']['ui_FDMA_0']['ip_revision']=='3'
assert bd['components']['axi_lite_reg_0']['ip_revision']=='9'
def check_ip_parameters(relative,expected):
    parameters=json.loads((root/relative).read_text(encoding='utf8'))['ip_inst']['parameters']['component_parameters']
    for key,value in expected.items():
        assert parameters[key][0]['value']==value,(key,parameters[key])
check_ip_parameters('project_1.srcs/sources_1/ip/fifo_256x512_1/fifo_256x512.xci',
                    {'Write_Data_Count':'true','Read_Data_Count':'true','Write_Data_Count_Width':'9','Read_Data_Count_Width':'9'})
check_ip_parameters('project_1.srcs/sources_1/ip/ila_fdma/ila_fdma.xci',
                    {'C_NUM_OF_PROBES':'4','C_PROBE3_WIDTH':'32'})
xpr=ET.parse(root/'project_1.xpr')
assert xpr.find(".//File[@Path='$PPRDIR/uisrc/06_ddr4_capture/capture_session_control.v']") is not None
top=(root/'uisrc/01_rtl/top.v').read_text(encoding='utf8')
assert '.SESSION_MODE(1)' in top and '.valid_host(session_valid)' in top
assert '.capture_ready_0      (capture_ready_pcie && session_valid)' in top
live=Path('D:/vivado_project/H7_CaptureControl')
snapshot=root/'host/H7_CaptureControl'
count=0
for p in snapshot.rglob('*'):
    if args.compare_live_host and p.is_file() and p.suffix in {'.cpp','.h','.ps1','.pro'}:
        counterpart=live/p.relative_to(snapshot)
        assert counterpart.is_file(),str(counterpart)
        assert sha256(p.read_bytes()).digest()==sha256(counterpart.read_bytes()).digest(),str(p)
        count+=1
print('PASS: V3 IP/BD widths, full mode, FDMA error net, FIFO counts, ILA and active XPR/top wiring')
if args.compare_live_host:print(f'PASS: {count} matching historical Qt source/build files; V3 client compatibility not asserted')
