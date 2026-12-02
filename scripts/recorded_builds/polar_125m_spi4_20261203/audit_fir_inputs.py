"""核对本轮生成的 FIR MIF 与实际 Q19 COE，关联此前线性频响数值分析。"""
from pathlib import Path
from decimal import Decimal
from hashlib import sha256
import json
import re

report = Path(__file__).resolve().parent
build = Path('D:/vbuild/H7_20261203_cdc')
previous = Path('D:/vbuild/H7_20261202_d4')
result = json.loads((report / 'fir_frequency_audit.json').read_text())
evidence = []
for entry in result['filters']:
    name = entry['name']
    relative = Path('project_1.srcs/sources_1/ip') / name / 'fir_q19.coe'
    coe = build / relative
    assert coe.read_bytes() == (previous / relative).read_bytes()
    tokens = coe.read_text().split('CoefData =', 1)[1].split(';', 1)[0].split(',')
    fixed = [Decimal(token.strip()) * (2**19) for token in tokens if token.strip()]
    # COE 用 18 位小数保存，Q19 分数可能有第 19 位；只容许远小于半 LSB 的文本舍入误差。
    serialization_error = max(abs(value-value.to_integral_value()) for value in fixed)
    assert serialization_error < Decimal('1e-9'), serialization_error
    coefficients = [int(value.to_integral_value()) for value in fixed]
    assert len(coefficients) == entry['taps'] == 334
    assert coefficients == coefficients[::-1]
    assert [min(coefficients), max(coefficients)] == entry['coefficient_integer_range']
    assert abs(sum(coefficients)/(2**19) - entry['dc_gain']) < 1e-14
    generated = build / 'project_1.gen/sources_1/ip' / name
    mif = generated / (name+'.mif')
    vhd = generated / 'sim' / (name+'.vhd')
    rows = [line.split() for line in mif.read_text().splitlines() if line.strip()]
    assert [int(row[2]) for row in rows] == list(range(167))
    values = [int(row[0],16) for row in rows]
    values = [value-2**32 if value >= 2**31 else value for value in values]
    assert values == coefficients[:167], 'Generated FIR coefficient memory differs from expected symmetric half'
    vhdl = vhd.read_text()
    for key, expected in [('C_NUM_TAPS',334),('C_COEF_FILE_LINES',167),('C_COEF_WIDTH',16),('C_DECIM_RATE',1)]:
        assert re.search(r'\b'+key+r'\s*=>\s*'+str(expected)+r'\b', vhdl), key
    evidence.append({'name':name, 'status':'PASS current generated coefficient memory matches quantized Q19 source exactly',
                     'maximum_coe_serialization_error_in_lsb':str(serialization_error),
                     'files':[{'path':str(path), 'sha256':sha256(path.read_bytes()).hexdigest()} for path in (coe,mif,vhd)]})
result['current_build_coefficient_memory_audit'] = evidence
(report / 'fir_frequency_audit.json').write_text(json.dumps(result,indent=2)+'\n',encoding='utf8')
print('PASS both actual generated FIR MIF files: 167 symmetric coefficients, 334 taps, signed 16-bit Q19; no FIR rate change')
