"""Replay the archived Gater at the pad, clock and stereo render interfaces."""

from math import exp2, log
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import as_float, float_word
from arm_delay_release import FixedDelay, arm, get, pair, put, regs, stack


class NativeGater(FixedDelay):
    def __init__(self):
        super().__init__()
        for address in (0x5D04CC, 0x5D051C, 0x5D054C, 0x5D055C, 0x5D05CC, 0x5D09EC, 0x5D0E0C):
            arm.hook_add(UC_HOOK_CODE, self.math, begin=address, end=address)

    @staticmethod
    def math(cpu, address, _size, _data):
        words = [cpu.reg_read(reg) for reg in regs]
        left, right = pair(*words[:2]), pair(*words[2:])
        if address in (0x5D04CC, 0x5D05CC):
            quotient = abs(left) // abs(right)
            if (left < 0) != (right < 0):
                quotient = -quotient
            result = quotient if address == 0x5D04CC else left - quotient * right
        elif address == 0x5D051C:
            result = int(as_float(words[0]))
        elif address == 0x5D055C:
            result = float_word(float(left))
        else:
            number = unpack("<d", pack("<II", *words[:2]))[0]
            value = log(number) if address == 0x5D0E0C else exp2(number) if address == 0x5D09EC else float(left)
            result = unpack("<Q", pack("<d", value))[0]
        cpu.reg_write(regs[0], result & 0xFFFFFFFF)
        cpu.reg_write(regs[1], (result >> 32) & 0xFFFFFFFF)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def start(self, x, y, bar, anchor=0):
        self.allocation = self.heap
        arm.mem_write(self.effect, bytes(0x100))
        self.call(0x1A0910, self.effect)
        assert get(self.effect)[0] == 0x7A2E18
        self.set_clock(bar, anchor)
        self.pad(x, y)
        self.enable(True)

    def set_clock(self, bar, anchor=0):
        low, high = unpack("<II", pack("<d", bar))
        put(stack, high)
        self.call(0x1A0C64, self.effect, anchor & 0xFFFFFFFF, anchor >> 32, low)

    def pad(self, x, y):
        self.call(0x1A0B7A, self.effect, float_word(x), float_word(y))

    def enable(self, enabled):
        self.call(0x1A0A82, self.effect, int(enabled))

    def render(self, position, left, right):
        frames = len(left)
        arm.mem_write(self.left, pack(f"<{frames}i", *left))
        arm.mem_write(self.right, pack(f"<{frames}i", *right))
        put(stack, self.right, frames, 0)
        self.call(0x1A0CD0, self.effect, position & 0xFFFFFFFF, position >> 32, self.left, count=2500 * frames)
        return tuple(unpack(f"<{frames}i", arm.mem_read(address, frames * 4)) for address in (self.left, self.right))
