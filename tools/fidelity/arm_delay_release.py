"""Replay Delay release and re-engagement in the archived TDJ1 renderer."""

from itertools import product
from math import cos, sin
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import ChannelFilter, float_word
from arm_hotcue_launch import arm, get, pair, put, regs, stack


class FixedDelay:
    effect, left, right, heap = 0x1001800, 0x1100000, 0x1120000, 0x1200000
    call = staticmethod(ChannelFilter.call)

    def __init__(self):
        arm.mem_map(self.left, 0x40000)
        arm.mem_map(self.heap, 0x100000)
        # Bridge system imports. The fixed-point DSP and buffer operations run in ARM.
        imports = ((0x5D0F4C, self.allocate), (0x5D05EC, self.sincos), (0x5D050C, self.fixdfdi),
                   (0x5D0F9C, self.memset), (0x5D0F7C, self.copy), (0x5D0F8C, self.copy))
        for address, bridge in imports:
            arm.hook_add(UC_HOOK_CODE, bridge, begin=address, end=address)

    @staticmethod
    def memset(cpu, _address, _size, _data):
        pointer, value, length = (cpu.reg_read(reg) for reg in regs[:3])
        cpu.mem_write(pointer, bytes((value & 255,)) * length)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    @staticmethod
    def copy(cpu, _address, _size, _data):
        destination, source, length = (cpu.reg_read(reg) for reg in regs[:3])
        cpu.mem_write(destination, bytes(cpu.mem_read(source, length)))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def allocate(self, cpu, _address, _size, _data):
        size = cpu.reg_read(regs[0])
        cpu.reg_write(regs[0], self.allocation)
        self.allocation += (size + 15) & ~15
        assert self.allocation <= self.heap + 0x100000
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    @staticmethod
    def sincos(cpu, _address, _size, _data):
        pointer, low, high = (cpu.reg_read(reg) for reg in regs[:3])
        angle = unpack("<d", pack("<II", low, high))[0]
        cpu.mem_write(pointer, pack("<dd", sin(angle), cos(angle)))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    @staticmethod
    def fixdfdi(cpu, _address, _size, _data):
        words = [cpu.reg_read(reg) for reg in regs[:2]]
        value = int(unpack("<d", pack("<II", *words))[0])
        cpu.reg_write(regs[0], value & 0xFFFFFFFF)
        cpu.reg_write(regs[1], (value >> 32) & 0xFFFFFFFF)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def start(self, x, y, period):
        self.allocation = self.heap
        self.call(0x19F00E, self.effect, count=1_000_000)
        self.set_period(period)
        self.call(0x19F280, self.effect, float_word(x), float_word(y))
        self.enable(True)
        return pair(*get(self.effect + 0x4C, 2))

    def set_period(self, period):
        low, high = unpack("<II", pack("<d", period))
        put(stack, high)
        self.call(0x19F312, self.effect, 0, 0, low)

    def enable(self, enabled):
        self.call(0x19F1C4, self.effect, int(enabled), count=1_000_000)

    def remaining(self):
        return pair(*get(self.effect + 0x5C, 2))

    def render(self, signal):
        count = len(signal)
        arm.mem_write(self.left, pack(f"<{count}i", *signal))
        arm.mem_write(self.right, bytes(count * 4))
        put(stack, self.right, count, 0)
        self.call(0x19F57C, self.effect, 0, 0, self.left, count=1000 * count)
        assert arm.mem_read(self.right, count * 4) == bytes(count * 4)
        return unpack(f"<{count}i", arm.mem_read(self.left, count * 4))


def replay(effect, x, y, period, block, action, probe=False):
    distance = effect.start(x, y, period)
    assert distance == min(65536, 3 * period // 16), distance
    impulse, lift, post_lift, restart = 2048, 4096, 5120, 6144
    rendered = []
    for start in range(0, post_lift + 2 * distance + block, block):
        if action != "hold" and start == lift:
            effect.enable(False)
            assert effect.remaining() == 882_000
        if action != "hold" and start == post_lift:
            expected = 882_000 - (post_lift - lift)
            assert effect.remaining() == expected
            effect.enable(False)
            assert effect.remaining() == expected
        if action == "restart" and start == restart:
            effect.enable(True)
            assert effect.remaining() == 0
        signal = [0] * block
        if start == impulse or (probe and start == post_lift):
            signal[0] = 1 << 22
        rendered.extend(effect.render(signal))
    return rendered, distance


def check_expiry(effect):
    block = 256
    silence = [0] * block
    effect.start(0.8, 1, 88_200)
    effect.render(silence)
    effect.enable(False)
    return_gain = effect.effect + 0xA8
    before_expiry, remainder = divmod(882_000, block)
    for _ in range(before_expiry):
        effect.render(silence)
    assert effect.remaining() == remainder
    assert get(return_gain)[0] == 0x7FFF7FFF
    effect.render(silence)
    assert effect.remaining() == remainder - block
    assert get(return_gain)[0] == 0x7FFF
    effect.render(silence)
    assert get(return_gain)[0] == 0
    cursor = get(effect.effect + 0x3C)
    assert effect.render([1 << 22] + silence[1:])[0] == 1 << 22
    assert get(effect.effect + 0x3C) == cursor


if __name__ == "__main__":
    effect = FixedDelay()
    cases = 0
    for x, y, period, block in product((0.1, 0.8), (0.4, 1), (44_100, 88_200), (128, 256)):
        hold, distance = replay(effect, x, y, period, block, "hold")
        lift, _ = replay(effect, x, y, period, block, "lift")
        probe, _ = replay(effect, x, y, period, block, "lift", probe=True)
        restart, _ = replay(effect, x, y, period, block, "restart")
        first = 2048 + distance
        second = first + distance
        assert abs(hold[first]) > 100_000, (x, y, period, block, hold[first])
        assert abs(hold[second]) > 10_000, (x, y, period, block, hold[second])
        assert hold == lift
        assert probe[:5120] == lift[:5120] and probe[5121:] == lift[5121:]
        assert probe[5120] - lift[5120] == 1 << 22
        assert not any(restart[first:])
        cases += 4
    check_expiry(effect)
    print(f"{cases} archived stereo renders passed at 44.1 kHz. Lift preserved echoes, blocked new input and armed a 20-second countdown. Re-engagement cleared the old signal.")
    print("The native countdown expired, the return gain faded to zero and the ring stopped advancing.")
