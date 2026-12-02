"""外部同步采集的独立语义合同；用于产生边界期望而非复制 RTL 状态机。"""
from dataclasses import dataclass

DATA_BASE = 0x00100000
DDR_END = 0x80000000
MAX_SAMPLES = 251200
DEFAULT_SAMPLES = 5000


def geometry(samples: int, produced: int = 0) -> tuple[int, int, int]:
    """返回紧密槽跨度、槽数量及下一帧地址。"""
    if not 8 <= samples <= MAX_SAMPLES or samples % 8:
        raise ValueError("窗口必须在 8..251200 点内且按 8 点对齐")
    stride = (samples + 31) // 32 * 32
    count = (DDR_END - DATA_BASE) // stride
    address = DATA_BASE + (produced % count) * stride
    assert DATA_BASE + count * stride <= DDR_END
    assert DDR_END - (DATA_BASE + count * stride) < stride
    return stride, count, address


@dataclass(frozen=True)
class Window:
    """以 FPGA 已识别同步沿的周期为时间零点，延迟零从下一拍采样。"""
    edge_cycle: int
    delay_cycles: int
    samples: int

    @property
    def first_cycle(self) -> int:
        return self.edge_cycle + self.delay_cycles + 1

    @property
    def last_cycle(self) -> int:
        return self.first_cycle + self.samples // 2 - 1

    def sample_indices(self) -> range:
        return range(self.first_cycle * 2, (self.last_cycle + 1) * 2, 4)


if __name__ == "__main__":
    for length in (8, 16, 24, 32, 40, 48, 56, 5000, 50000, 251200):
        for cursor in (0, 1, 0x7FFFFFFF, 0xFFFFFFFF):
            stride, count, address = geometry(length, cursor)
            assert address % 32 == 0 and address + stride <= DDR_END
        for delay in (0, 1, 13, 0xFFFFFFFF):
            window = Window(100, delay, length)
            assert len(window.sample_indices()) == length // 4
            assert window.sample_indices().step == 4
            assert window.last_cycle - window.first_cycle + 1 == length // 2
    for invalid in (0, 1, 7, 9, 4999, 251208, 0xFFFFFFFF):
        try:
            geometry(invalid)
        except ValueError:
            continue
        raise AssertionError("非法长度未拒绝")
    assert geometry(5000)[:2] == (5024, 427236)
    print("PASS: decimated geometry, full DDR bounds, 4:1 sample selection and unchanged window duration")
