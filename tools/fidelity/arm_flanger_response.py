"""Run the archived Flanger LFO, delay and wet/dry paths."""

from itertools import product
from math import cos, sin
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import as_float, float_word
from arm_delay_release import FixedDelay, arm, get, pair, put, regs, stack


bar_multipliers = (16, 8, 4, 2, 1, 0.5, 0.375, 0.25, 0.1875, 0.125, 0.0625)
amplitude = 1 << 22


class NativeFlanger(FixedDelay):
    def __init__(self):
        super().__init__()
        imports = {
            0x5D045C: self.unwind_registration, 0x5D047C: self.unwind_registration,
            0x5D055C: self.floatdisf, 0x5D051C: self.fixsfdi, 0x5D05CC: self.signed_mod,
            0x5D083C: self.trig, 0x5D14FC: self.trig,
        }
        for address, bridge in imports.items():
            arm.hook_add(UC_HOOK_CODE, bridge, begin=address, end=address)

    @staticmethod
    def unwind_registration(cpu, _address, _size, _data):
        # The renderer does not unwind in the replay.
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    @staticmethod
    def floatdisf(cpu, _address, _size, _data):
        value = pair(*(cpu.reg_read(reg) for reg in regs[:2]))
        cpu.reg_write(regs[0], float_word(float(value)))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    @staticmethod
    def result64(cpu, result):
        cpu.reg_write(regs[0], result & 0xFFFFFFFF)
        cpu.reg_write(regs[1], (result >> 32) & 0xFFFFFFFF)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    @staticmethod
    def fixsfdi(cpu, _address, _size, _data):
        NativeFlanger.result64(cpu, int(as_float(cpu.reg_read(regs[0]))))

    @staticmethod
    def signed_mod(cpu, _address, _size, _data):
        words = [cpu.reg_read(reg) for reg in regs]
        n, d = pair(*words[:2]), pair(*words[2:])
        result = abs(n) % abs(d)
        NativeFlanger.result64(cpu, -result if n < 0 else result)

    @staticmethod
    def trig(cpu, address, _size, _data):
        operation = cos if address == 0x5D083C else sin
        cpu.reg_write(regs[0], float_word(operation(as_float(cpu.reg_read(regs[0])))))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def start(self, x, y, bar):
        self.allocation = self.heap
        arm.mem_write(self.effect, bytes(0x200))
        self.call(0x19F704, self.effect, count=1_000_000)
        assert get(self.effect)[0] == 0x7A2DC8
        self.set_period(bar)
        self.pad(x, y)
        self.enable(True)

    def set_period(self, bar):
        low, high = unpack("<II", pack("<d", bar))
        put(stack, high)
        self.call(0x19FC04, self.effect, 0, 0, low)

    def pad(self, x, y):
        self.call(0x19FC6E, self.effect, float_word(x), float_word(y))

    def enable(self, enabled):
        self.call(0x19FD04, self.effect, int(enabled))

    def period(self):
        return pair(*get(self.effect + 0x54, 2))

    def phase(self):
        return pair(*get(self.effect + 0x5C, 2))

    def render(self, left, right=None):
        count = len(left)
        arm.mem_write(self.left, pack(f"<{count}i", *left))
        arm.mem_write(self.right, bytes(count * 4) if right is None else pack(f"<{count}i", *right))
        put(stack, self.right, count, 0)
        self.call(0x19FD2C, self.effect, 0, 0, self.left, count=1500 * count)
        return tuple(unpack(f"<{count}i", arm.mem_read(address, count * 4)) for address in (self.left, self.right))


if __name__ == "__main__":
    flanger = NativeFlanger()
    cases = 0
    for index, bar, amount in product(range(11), (66150, 88200), (0, 0.3, 0.6, 1)):
        flanger.start((index + 0.5) / 11, amount, bar)
        assert get(flanger.effect + 0x44)[0] == index
        assert flanger.period() == int(bar * bar_multipliers[index])
        flanger.render([0] * 512)
        left, right = flanger.render([amplitude] + [0] * 127)
        dry = int((1 - amount) * 32767)
        expected = amplitude if dry == 32767 else amplitude * dry // 32768
        assert abs(left[0] - expected) <= 128, (index, bar, amount, left[0], expected)
        assert 0 < max(map(abs, left[1:])) if amount else not any(left[1:])
        assert right[0] == 0 and right[1:] == left[1:]
        cases += 1

    flanger.start(0, 1, 88200)
    edges = 0
    for step in range(1, 11):
        boundary = float_word(step / 11)
        for word in range(boundary - 1, boundary + 2):
            x = as_float(word)
            index = int(as_float(float_word(x * 11)))
            flanger.pad(x, 1)
            assert flanger.period() == int(88200 * bar_multipliers[index])
            edges += 1
    flanger.pad(1, 1)
    assert flanger.period() == int(88200 * bar_multipliers[-1])
    print(f"{cases} archived Flanger controls and {edges + 1} edge cases passed.")

    for amount in (0.3, 0.6, 1):
        flanger.start(1, amount, 88200)
        flanger.render([0] * 512)
        left, right = flanger.render([0] * 128, [amplitude] + [0] * 127)
        assert not any(left) and not any(right[1:])
        assert abs(right[0] - (1 - amount) * amplitude) <= 256

    flanger.start(0.5, 1, 88200)
    period = flanger.period()
    for eighth, expected in enumerate((0, 0.5, 0, 0.5, 0, -0.5, 0, -0.5)):
        put(flanger.effect + 0x5C, period * eighth // 8, 0)
        flanger.call(0x191DB8, flanger.left, flanger.effect + 0x48)
        assert abs(as_float(get(flanger.left)[0]) - expected) < 0.001

    flanger.start(0, 1, 88200)
    flanger.render([0] * 512)
    flanger.pad(0.1, 1)
    assert flanger.phase() == 256
    flanger.enable(False)
    for _ in range(2):
        flanger.render([0] * 128)
    assert flanger.phase() == 512
    flanger.render([0] * 128)
    assert flanger.phase() == 512
    flanger.enable(True)
    flanger.render([0] * 128)
    assert flanger.phase() == 640
    print("Archived triangle phase, phase scaling, dry mix, wet source and lift checks passed.")
