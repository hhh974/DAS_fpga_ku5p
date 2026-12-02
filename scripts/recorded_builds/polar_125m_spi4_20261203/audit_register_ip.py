"""检查实际参与本轮链接的会话寄存器 DCP，避免误用旧接口缓存。"""
from pathlib import Path
from hashlib import sha256
from zipfile import ZipFile
import json
import re

report = Path(__file__).resolve().parent
build = Path('D:/vbuild/H7_20261203_cdc')
generated = build / 'project_1.gen/sources_1/bd/system/ip/system_axi_lite_reg_0_0/system_axi_lite_reg_0_0.dcp'
run = build / 'project_1.runs/system_axi_lite_reg_0_0_synth_1/system_axi_lite_reg_0_0.dcp'
digest = sha256(generated.read_bytes()).hexdigest()
assert digest == sha256(run.read_bytes()).hexdigest(), 'Generated and synthesized register IP differ'
baseline = json.loads((report.parent / 'b4/register_ip_port_audit.json').read_text())
assert digest == baseline['dcp_sha256'], 'Previously verified same-source IP changed'
with ZipFile(generated) as archive:
    assert archive.testzip() is None
    text = archive.read('system_axi_lite_reg_0_0_stub.v').decode()
expected = {'session_request': ['output', 1], 'session_payload': ['output', 232],
            'session_busy': ['input', 1], 'session_response': ['input', 640],
            'capture_raw_adc': ['output', 1]}
actual = {}
for name, (direction, width) in expected.items():
    matches = re.findall(r'\b(input|output)\s*(?:\[(\d+):(\d+)\])?\s*' + name + r'\s*;', text)
    assert len(matches) == 1, (name, matches)
    kind, upper, lower = matches[0]
    bits = abs(int(upper) - int(lower)) + 1 if upper else 1
    actual[name] = [kind, bits]
    assert actual[name] == [direction, width], (name, actual[name])
result = {'status':'PASS', 'source':'Actual linked IP DCP embedded interface; same SHA as previously rebuilt and opened IP run',
          'generated_dcp':str(generated), 'run_dcp':str(run),
          'dcp_sha256':digest, 'ports':actual, 'initial_console_port_listing_truncated':True}
(report / 'register_ip_port_audit.json').write_text(json.dumps(result, ensure_ascii=False, indent=2)+'\n', encoding='utf8')
print('PASS actual linked register IP DCP: command 232 bits, response 640 bits, same validated checkpoint')
