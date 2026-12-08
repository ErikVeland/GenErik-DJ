"""Replay the archived TDJ1 deck EQ gain setter and stereo renderer."""

from cmath import exp
from itertools import product
from math import log10, pi, sin, sqrt, tan
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import ChannelFilter, float_word, gain_db
from arm_hotcue_launch import arm, put, regs, root, stack


class DeckEQ:
    effect = root + 0x1800
    left = 0x1100000
    right = 0x1110000
    scratch = 0x1120000
    call = staticmethod(ChannelFilter.call)

    def __init__(self):
        arm.mem_map(self.left, 0x40000)
        self.next_allocation = self.scratch
        # The live filters use the fixed coefficients loaded after 0x19ECE0.
        # That call computes coefficients for a temporary stack object only.
        for address in (0x19ECE0, 0x5D045C, 0x5D047C, 0x5D04CC, 0x5D0F4C, 0x5D0F9C, 0x5CD2F0):
            arm.hook_add(UC_HOOK_CODE, self.system_call, begin=address, end=address)

    def system_call(self, cpu, address, _size, _data):
        r0, r1, r2, r3 = (cpu.reg_read(register) for register in regs)
        if address == 0x5D0F4C:
            assert r0 == 0x4000
            cpu.reg_write(regs[0], self.next_allocation)
            self.next_allocation += r0
        elif address == 0x5D0F9C:
            cpu.mem_write(r0, bytes((r1,)) * r2)
        elif address == 0x5CD2F0:
            cpu.mem_write(r0, bytes(cpu.mem_read(r1, r2)))
        elif address == 0x5D04CC:
            numerator, denominator = unpack("<qq", pack("<4I", r0, r1, r2, r3))
            assert denominator > 0
            quotient = abs(numerator) // denominator
            if numerator < 0:
                quotient = -quotient
            cpu.reg_write(regs[0], quotient & 0xFFFFFFFF)
            cpu.reg_write(regs[1], (quotient >> 32) & 0xFFFFFFFF)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def configure(self, x, y, z):
        self.next_allocation = self.scratch
        arm.mem_write(self.effect, bytes(0x16C))
        self.call(0x19E6F2, self.effect)
        self.call(0x19E7E8, self.effect, *map(float_word, (x, y, z)))
        low, mid, high = unpack("<3i", arm.mem_read(self.effect + 0x144, 12))
        return tuple(abs(value) / (1 << 24) for value in (low, mid, high))

    def render(self, signal):
        self.call(0x19E774, self.effect, 1)
        rendered = []
        for start in range(0, len(signal), 1024):
            block = signal[start:start + 1024]
            frames = len(block)
            put(self.left, *block)
            arm.mem_write(self.right, bytes(frames * 4))
            put(stack, self.right, frames, 0)
            self.call(0x19E9C0, self.effect, 0, 0, self.left, count=1200 * frames)
            assert not any(arm.mem_read(self.right, frames * 4))
            rendered.extend(unpack(f"<{frames}i", arm.mem_read(self.left, frames * 4)))
        return rendered


def crossover(rate, frequency, cutoff):
    delay = exp(-2j * pi * frequency / rate)
    k = tan(pi * cutoff / rate)
    low = 1 + delay
    high = 1 - delay
    denominator = high**2 + sqrt(3) * k * low * high + (k * low)**2
    return (k * low)**2 / denominator, high**2 / denominator


def archive_response(rate, frequency, gains):
    low, low_highpass = crossover(rate, frequency, 300)
    high_lowpass, high = crossover(rate, frequency, 4000)
    return abs(-gains[0] * low + gains[1] * low_highpass * high_lowpass - gains[2] * high)


if __name__ == "__main__":
    rate, settle, measure = 44_100, 2048, 8820
    frequencies = (50, 100, 250, 500, 1000, 2500, 5000, 10_000)
    phases = [[2 * pi * frequency * i / rate for i in range(settle + measure)] for frequency in frequencies]
    level = 70_000
    signal = [round(level * sum(map(sin, points))) for points in zip(*phases)]
    eq = DeckEQ()
    worst_error = 0.0
    print("Axis Position   Low Mid High targets (dB)   " + " ".join(map(str, frequencies)) + " Hz")
    for axis, position in product(range(3), (0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 1)):
        values = [0.5] * 3
        values[axis] = position
        gains = eq.configure(*values)
        output = eq.render(signal)
        travel = 2 * position - 1
        actual_db = tuple(20 * log10(gain) for gain in gains)
        expected_db = [0] * 3
        expected_db[(0, 2, 1)[axis]] = (-20 if travel < 0 else 12) * travel**2
        assert all(abs(a - b) < 0.07 for a, b in zip(actual_db, expected_db))
        measured = [gain_db(output[settle:], phase[settle:], level) for phase in phases]
        if position == 0.5:
            assert gains == (1, 1, 1)
            assert output == signal
        else:
            for frequency, gain in zip(frequencies, measured):
                expected = 20 * log10(archive_response(rate, frequency, gains))
                error = abs(gain - expected)
                assert error < 0.08, (axis, position, frequency, gain, expected)
                worst_error = max(worst_error, error)
        targets = " ".join(f"{gain:7.3f}" for gain in actual_db)
        response = " ".join(f"{gain:7.3f}" for gain in measured)
        print(f"{'XYZ'[axis]} {position:5.3f}   {targets}   {response}", flush=True)
    print(f"27 archived renders passed at {rate} Hz. Largest active response error: {worst_error:.3f} dB.")
