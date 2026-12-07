"""Replay Reverb and Iceverb release in the archived TDJ1 ARMv7 renderers."""

from itertools import product
from math import exp
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import ChannelFilter, as_float, float_word
from arm_delay_release import FixedDelay
from arm_hotcue_launch import arm, get, pair, put, regs, stack


class NativeReverb(FixedDelay):
    effect = 0x1400000

    def __init__(self):
        super().__init__()
        arm.mem_map(self.effect, 0x80000)
        imports = ((0x5D051C, self.fixsfdi), (0x5D09DC, self.exponential), (0x5D09FC, ChannelFilter.exp2f))
        for address, bridge in imports:
            arm.hook_add(UC_HOOK_CODE, bridge, begin=address, end=address)

    @staticmethod
    def fixsfdi(cpu, _address, _size, _data):
        value = int(as_float(cpu.reg_read(regs[0])))
        cpu.reg_write(regs[0], value & 0xFFFFFFFF)
        cpu.reg_write(regs[1], (value >> 32) & 0xFFFFFFFF)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    @staticmethod
    def exponential(cpu, _address, _size, _data):
        words = [cpu.reg_read(reg) for reg in regs[:2]]
        value = unpack("<d", pack("<II", *words))[0]
        result = unpack("<II", pack("<d", exp(value)))
        for reg, word in zip(regs, result):
            cpu.reg_write(reg, word)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def start(self, ice, x, y):
        arm.mem_write(self.effect, bytes(0x80000))
        self.allocation = self.heap
        self.ice = ice
        constructor = 0x1A1754 if ice else 0x1A3632
        self.call(constructor, self.effect, count=1_000_000)
        self.call(0x1A1AFC if ice else 0x1A36D8, self.effect, float_word(x), float_word(y), count=250_000)
        self.enable(True)

    def enable(self, active):
        self.call(0x1A19E8 if self.ice else 0x1A368C, self.effect, int(active), count=250_000)

    def remaining(self):
        if self.ice:
            return unpack("<i", arm.mem_read(self.effect + 0x4C, 4))[0]
        return pair(*get(self.effect + 0x43B20, 2))

    def render(self, signal, right_signal=None):
        count = len(signal)
        arm.mem_write(self.left, pack(f"<{count}i", *signal))
        right = bytes(count * 4) if right_signal is None else pack(f"<{count}i", *right_signal)
        arm.mem_write(self.right, right)
        put(stack, self.right, count, 0)
        self.call(0x1A1C90 if self.ice else 0x1A48CA, self.effect, 0, 0, self.left, count=1000 * count)
        return tuple(unpack(f"<{count}i", arm.mem_read(address, count * 4)) for address in (self.left, self.right))


def replay(reverb, ice, x, y, release, later_impulse, restart=False):
    reverb.start(ice, x, y)
    block, first, lift, later = 128, 2048, 4096, 8192
    seconds = 4.5 + 4.603 * y if ice else min(10, 0.2 + 20 * x)
    amplitude = 1 << 22
    output = [], []
    countdown = None
    for frame in range(0, 32_768, block):
        if release and frame == lift:
            reverb.enable(False)
            countdown = reverb.remaining()
            assert abs(countdown - int(44_100 * seconds)) <= 1
        if release and frame == later:
            assert reverb.remaining() == countdown - (later - lift)
            reverb.enable(False)
            assert reverb.remaining() == countdown - (later - lift)
        if restart and frame == later:
            reverb.enable(True)
        signal = [0] * block
        if frame == first or (later_impulse and frame == later):
            signal[0] = amplitude
        left, right = reverb.render(signal)
        output[0].extend(left)
        output[1].extend(right)
    if later_impulse:
        assert abs(output[0][later] - amplitude) < 100_000
    return output


def check_expiry(reverb, ice):
    block = 128
    silence = [0] * block
    reverb.start(ice, 0, 0.3)
    reverb.render(silence)
    reverb.enable(False)
    while reverb.remaining() > 0:
        reverb.render(silence)
    remaining = reverb.remaining()
    dry = [1 << 22] + silence[1:]
    assert reverb.render(dry) == (tuple(dry), tuple(silence))
    assert reverb.remaining() == remaining


if __name__ == "__main__":
    reverb = NativeReverb()
    cases = 0
    for ice, x, y in product((False, True), (0, 0.1, 0.5, 1), (0.3, 1)):
        hold = replay(reverb, ice, x, y, False, False)
        lift = replay(reverb, ice, x, y, True, False)
        probe = replay(reverb, ice, x, y, True, True)
        restart = replay(reverb, ice, x, y, True, False, restart=True)
        # The shortest Reverb expires during this fixture. Compare its live tail before that point.
        horizon = 4096 + 128 * 68 if not ice and x == 0 else 32_768
        for channel in range(2):
            assert hold[channel][:horizon] == lift[channel][:horizon]
            assert lift[channel][:horizon] == restart[channel][:horizon]
        assert max(map(abs, lift[0][4096:horizon])) > 15
        assert abs(probe[0][8192] - lift[0][8192] - (1 << 22)) <= 1
        assert probe[0][:8192] == lift[0][:8192] and probe[0][8193:] == lift[0][8193:]
        assert probe[1] == lift[1]
        cases += 4
    for ice in (False, True):
        check_expiry(reverb, ice)
    print(f"{cases} archived stereo renders and both full countdowns passed at 44.1 kHz.")
    print("Lift closes the feed, keeps the old tail and leaves new audio dry. A fresh press preserves the tail.")
    print("Reverb runs for 0.2 + 20 * X seconds (maximum 10). Iceverb runs for 4.5 + 4.603 * Y seconds.")
