"""双偏振 RAW 的独立算术合同；不读取 RTL 内部计数器。"""

from pathlib import Path
import json


def geometry(samples, mode, produced=0):
    """N 为每路源样点数；返回有效字节、跨度、槽数及下一帧地址。"""
    if samples not in range(8, 251201, 8) or mode not in (0, 1, 2):
        raise ValueError("窗口或模式非法")
    payload = samples * (1, 2, 4)[mode]
    stride = (payload + 31) // 32 * 32
    slots = 0x7FF00000 // stride
    return payload, stride, slots, 0x100000 + produced % slots * stride


def signed_word(code):
    """AD9694 的十四位补码存成十六位补码。"""
    return (code & 0x3FFF) | (0xC000 if code & 0x2000 else 0)


def interleave(x_samples, y_samples):
    """每个时间点先 X 后 Y，均按小端存储。"""
    if len(x_samples) != len(y_samples):
        raise ValueError("两路样点数不同")
    return b"".join(signed_word(code).to_bytes(2, "little")
                    for pair in zip(x_samples, y_samples) for code in pair)


def verify():
    """穷举全部合法 N 和三种模式，并核对回卷及累计服务预算。"""
    checked = 0
    for samples in range(8, 251201, 8):
        for mode in range(3):
            payload, stride, slots, address = geometry(samples, mode)
            assert payload <= stride < payload + 32
            assert address == 0x100000 and stride % 32 == 0
            assert slots * stride <= 0x7FF00000 < (slots + 1) * stride
            for cursor in (slots - 1, slots, 2**32 + 3, 2**64 - 1):
                frame_address = geometry(samples, mode, cursor)[3]
                assert 0x100000 <= frame_address <= 0x80000000 - stride
            if mode == 2:
                assert payload == stride == samples * 4
                assert stride // 32 == samples // 8
            checked += 1
    assert geometry(5000, 2) == (20000, 20000, 107321, 0x100000)
    assert interleave([0, 8191, 8192, 16383], [1, 16383, 8192, 8191]).hex() == (
        "00000100ff1fffff00e000e0ffffff1f")
    backlog = 0
    peaks = []
    for incoming, departed in ((16000, 0), (16000, 24000), (16000, 0)):
        backlog = max(0, backlog + incoming - departed)
        peaks.append(backlog)
    assert peaks == [16000, 8000, 24000]
    print(f"PASS geometry: {checked} mode/length combinations; signed XY; backlog=750 beats")
    return {"geometry_cases": checked, "backlog_bytes": peaks,
            "default_xy": geometry(5000, 2), "rtl_simulation": False}


if __name__ == "__main__":
    result = verify()
    report = Path(__file__).resolve().parents[1] / "_report/polarization_xy/model.json"
    report.parent.mkdir(parents=True, exist_ok=True)
    report.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
