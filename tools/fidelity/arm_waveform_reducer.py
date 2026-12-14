"""Replay the TDJ1 scrolling waveform reducer before viewport projection."""

import hashlib
import json
import math
import struct
import sys
from pathlib import Path

from unicorn import UC_ARCH_ARM, UC_HOOK_CODE, UC_MODE_THUMB, Uc
from unicorn.arm_const import (
    UC_ARM_REG_C1_C0_2, UC_ARM_REG_FPEXC, UC_ARM_REG_LR, UC_ARM_REG_PC,
    UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3, UC_ARM_REG_SP,
)


REFERENCE_SHA256 = "9d4f0e78c58bc2bff472c2fcf0e7433d9c0d72c950b4b6ff55dec98ae69d2fa7"
FRAMES = 4096
SAMPLE_RATE = 44_100
AMPLITUDE = 8192
# Supply mono values in a signed 16-bit numerical range.
LEVELS = ((0, 32), (32, 16), (48, 8), (56, 4), (60, 2), (62, 1))
REGISTERS = (UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3)
REDUCER_STATE = 0x900000


class WaveformReducer:
    def __init__(self, archive):
        self.cpu = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
        self.cpu.mem_map(0x4000, 0x7FC000)
        self.cpu.mem_write(0x4000, archive[0x4000:0x800000])
        self.cpu.mem_map(0x900000, 0x20000)
        self.cpu.reg_write(UC_ARM_REG_C1_C0_2, 0xF00000)
        self.cpu.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
        for routine in (0x5D0F9C, 0x5D178C):
            self.cpu.hook_add(UC_HOOK_CODE, self.library_call, begin=routine, end=routine)

    @staticmethod
    def library_call(cpu, address, _size, _data):
        first, second, third, _ = [cpu.reg_read(register) for register in REGISTERS]
        if address == 0x5D0F9C:
            cpu.mem_write(first, bytes([second & 255]) * third)
        else:
            operand, = struct.unpack("<d", struct.pack("<II", first, second))
            low, high = struct.unpack("<II", struct.pack("<d", math.tanh(operand)))
            cpu.reg_write(UC_ARM_REG_R0, low)
            cpu.reg_write(UC_ARM_REG_R1, high)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def call(self, entry, arguments, fifth=0):
        stack, sentinel = 0x91F000, 0x91F800
        self.cpu.mem_write(stack, struct.pack("<I", fifth))
        self.cpu.reg_write(UC_ARM_REG_SP, stack)
        self.cpu.reg_write(UC_ARM_REG_LR, sentinel | 1)
        for register, value in zip(REGISTERS, arguments):
            self.cpu.reg_write(register, value)
        self.cpu.emu_start(entry | 1, sentinel, count=2_000_000)
        assert self.cpu.reg_read(UC_ARM_REG_PC) == sentinel
        return self.cpu.reg_read(UC_ARM_REG_R0)

    def reset_reducer(self, mode=5):
        self.cpu.mem_write(REDUCER_STATE, bytes(4096))
        self.call(0x30F7B0, (REDUCER_STATE + 16, mode))
        self.call(0x17274, (REDUCER_STATE,))

    def reduce_block(self, signal):
        source, destination, length = 0x901000, 0x910000, 0x910FFC
        frames = len(signal)
        assert frames in (2048, FRAMES)
        self.cpu.mem_write(source, struct.pack(f"<{frames}f", *signal))
        self.cpu.mem_write(destination, bytes(4096))
        assert self.call(0x1721C, (REDUCER_STATE, source, frames, destination), length) == 1
        size, = struct.unpack("<I", self.cpu.mem_read(length, 4))
        assert size == frames // 4
        return bytes(self.cpu.mem_read(destination, size))

    def reduce(self, signal, mode=5):
        assert len(signal) == FRAMES
        self.reset_reducer(mode)
        return list(struct.iter_unpack("<4h", self.reduce_block(signal)))


def fine_records(records):
    return records[:32] + records[64:96]


def peak_reduction_differences(records):
    differences = [0] * 4
    for block in (0, 64):
        for (fine, _), (coarse, count) in zip(LEVELS, LEVELS[1:]):
            for index in range(count):
                left = records[block + fine + 2 * index]
                right = records[block + fine + 2 * index + 1]
                combined = records[block + coarse + index]
                for lane in range(4):
                    differences[lane] += combined[lane] != max(left[lane], right[lane])
    return differences


def main():
    archive = Path(sys.argv[1]).read_bytes()
    assert hashlib.sha256(archive).hexdigest() == REFERENCE_SHA256
    reducer = WaveformReducer(archive)
    assert not any(any(record) for record in reducer.reduce([0.0] * FRAMES))

    tones, attacks = [], []
    for lane, frequency in enumerate((60, 1000, 6000)):
        signal = [AMPLITUDE * math.sin(math.tau * frequency * i / SAMPLE_RATE) for i in range(FRAMES)]
        records = reducer.reduce(signal)
        for mode in (6, 7):
            assert reducer.reduce(signal, mode) == records
        peaks = [max(record[index] for record in fine_records(records)) for index in range(4)]
        assert max(range(3), key=peaks.__getitem__) == lane
        mismatches = peak_reduction_differences(records)
        assert all(count > 0 for count in mismatches[:3]) and mismatches[3] == 0
        tones.append({"frequency_hz": frequency, "fine_lane_peaks": peaks, "peak_reduction_differences": mismatches})

    for frame, first, high_peak in ((255, 4, 5), (256, 4, 6), (640, 10, 12), (704, 11, 13),
                                   (1984, 31, 33), (2047, 32, 33), (2048, 32, 34)):
        signal = [0.0] * FRAMES
        signal[frame] = AMPLITUDE
        records = fine_records(reducer.reduce(signal))
        assert next(index for index, record in enumerate(records) if any(record)) == first
        assert max(range(len(records)), key=lambda index: records[index][2]) == high_peak
        attacks.append({"frame": frame, "first_nonzero_bin": first, "high_peak_bin": high_peak})

    print(json.dumps({"reference_sha256": REFERENCE_SHA256, "frames": FRAMES, "sample_rate": SAMPLE_RATE,
                      "amplitude": AMPLITUDE, "frames_per_level": [2048 // count for _, count in LEVELS],
                      "tones": tones, "attacks": attacks}, indent=2))


if __name__ == "__main__":
    main()
