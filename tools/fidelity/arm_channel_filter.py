"""Measure the archived deck filter at 44.1 kHz with a synthetic stereo signal."""

from cmath import exp
from itertools import product
from math import cos, exp2, log10, pi, sin
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, get, put, regs, root, sentinel, stack


def float_word(value):
    return unpack("<I", pack("<f", value))[0]


def as_float(word):
    return unpack("<f", pack("<I", word))[0]


class ChannelFilter:
    effect = root + 0x1800
    left = 0x1100000
    right = 0x1120000

    def __init__(self):
        arm.mem_map(self.left, 0x40000)
        # The archive uses the system exp2f for the note-to-frequency conversion.
        arm.hook_add(UC_HOOK_CODE, self.exp2f, begin=0x5D09FC, end=0x5D09FC)

    @staticmethod
    def exp2f(cpu, _address, _size, _data):
        cpu.reg_write(regs[0], float_word(exp2(as_float(cpu.reg_read(regs[0])))))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    @staticmethod
    def call(address, *arguments, count=12_000):
        arm.reg_write(UC_ARM_REG_SP, stack)
        arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
        for register, argument in zip(regs, arguments):
            arm.reg_write(register, argument)
        arm.emu_start(address | 1, sentinel, count=count)
        assert arm.reg_read(UC_ARM_REG_PC) == sentinel

    def render(self, x, y, signal):
        count = len(signal)
        self.call(0x1AAC56, self.effect)
        self.call(0x1AAD30, self.effect, float_word(x), float_word(y))
        targets = tuple(as_float(get(self.effect + offset)[0]) for offset in (0x44, 0x58))
        self.call(0x1AADF0, self.effect, 1)
        put(self.left, *signal)
        arm.mem_write(self.right, bytes(count * 4))
        put(stack, self.right, count, 0)
        self.call(0x1AAE10, self.effect, 0, 0, self.left, count=800 * count)
        assert arm.mem_read(self.right, count * 4) == bytes(count * 4)
        return unpack(f"<{count}i", arm.mem_read(self.left, count * 4)), targets


def response(rate, frequency, x, y):
    signed_x = 2 * x - 1
    travel = max(0, abs(signed_x) - 0.1)
    if not travel:
        return 1
    note = 131 - 88 * travel / 0.9 if signed_x < 0 else 30 + 82 * travel / 0.9
    angle = pi * (440 * exp2((note - 69) / 12)) / rate
    warped = angle + angle**3 / 3 + 2 * angle**5 / 15
    delay = exp(-2j * pi * frequency / rate)
    numerator = warped * (1 + delay) if signed_x < 0 else 1 - delay
    pole = numerator / (1 - delay + warped * (1 + delay))
    feedback = 2.8 * (0.4 * y) * (2 - 0.4 * y)
    wet = min(1, travel / 0.072)
    transfer = (1 + feedback) * pole**4 / (1 + feedback * pole**4)
    return abs(1 + wet * (transfer - 1))


def gain_db(samples, phases, level):
    sine = sum(sample * sin(phase) for sample, phase in zip(samples, phases))
    cosine = sum(sample * cos(phase) for sample, phase in zip(samples, phases))
    return 20 * log10(max(1e-6, abs(complex(sine, cosine)) / (level * len(samples) / 2)))


if __name__ == "__main__":
    rate = 44_100
    settle, measure = rate // 20, rate // 10
    frequencies = (50, 100, 250, 500, 1000, 2500, 5000, 10_000)
    phases = [[2 * pi * frequency * i / rate for i in range(settle + measure)] for frequency in frequencies]
    level = 70_000
    signal = [round(level * sum(map(sin, points))) for points in zip(*phases)]
    filter = ChannelFilter()
    positions = (0, 0.125, 0.25, 0.375, 0.449, 0.45, 0.451, 0.5, 0.549, 0.55, 0.551, 0.625, 0.75, 0.875, 1)
    worst_error, compared = 0.0, 0
    for x, y in product(positions, (0, 0.5, 1)):
        rendered, (cutoff, resonance) = filter.render(x, y, signal)
        expected_cutoff = x / 0.9 if x < 0.45 else 0.5 + (x - 0.55) / 0.9 if x > 0.55 else 0.5
        assert abs(cutoff - expected_cutoff) < 1e-7
        assert abs(resonance - 0.7 * (0.4 * y) * (2 - 0.4 * y)) < 1e-7
        actual = [gain_db(rendered[settle:], phase[settle:], level) for phase in phases]
        print(f"X {x:5.3f} Y {y:3.1f}: " + " ".join(f"{gain:7.2f}" for gain in actual))
        for frequency, gain in zip(frequencies, actual):
            expected = 20 * log10(response(rate, frequency, x, y))
            if expected < -60:
                continue
            error = abs(gain - expected)
            assert error < 0.12, (x, y, frequency, gain, expected)
            worst_error = max(worst_error, error)
            compared += 1
    print(f"{len(positions) * 3} archived renders and {compared} measured points passed. "
          f"Largest error: {worst_error:.3f} dB.")
