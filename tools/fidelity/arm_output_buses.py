"""Replay TDJ1's software master, headphone and recording output stage."""

from itertools import product
from struct import unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import (
    UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R5, UC_ARM_REG_R6,
    UC_ARM_REG_R7, UC_ARM_REG_R8, UC_ARM_REG_SL, UC_ARM_REG_SP,
)

from arm_channel_filter import float_word
from arm_channel_volume import ChannelVolume
from arm_hotcue_launch import arm, get, put, regs, root, stack


class OutputBuses(ChannelVolume):
    engine = root + 0x2000
    clock = root + 0x2500
    command = root + 0x2600
    dry_left, dry_right, cue_left, cue_right, main_left, main_right, phones_left, phones_right = range(
        0x1100000, 0x1108000, 0x1000
    )

    def __init__(self):
        super().__init__()
        arm.mem_map(self.dry_left, 0x8000)
        for address in (0x5CD2F0, 0x1901BE):
            arm.hook_add(UC_HOOK_CODE, self.capture, begin=address, end=address)
        self.recording = None

    def capture(self, cpu, address, _size, _data):
        r0, r1, r2, r3 = (cpu.reg_read(register) for register in regs)
        if address == 0x5CD2F0:
            cpu.mem_write(r0, bytes(cpu.mem_read(r1, r2)))
        else:
            right, frames, upper = get(stack, 3)
            assert not upper and (r1, r2) == (0, 0)
            self.recording = tuple(
                unpack(f"<{frames}i", arm.mem_read(buffer, frames * 4))
                for buffer in (r3, right)
            )
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def controls(self, master, monitor, blend, reset=False):
        if reset:
            arm.mem_write(self.engine, bytes(0x300))
            for offset in (0x194, 0x1A0, 0x1AC, 0x1B8):
                arm.mem_write(self.engine + offset + 8, bytes((1,)))
        for address, position in ((0x16FF62, master), (0x16FF58, monitor), (0x16FF7A, blend)):
            put(self.command, float_word(position))
            self.call(address, self.engine, self.command)

    def render_output(self, frames, levels=(1 << 19, 1 << 18, 1 << 17, 1 << 16), buffers=4):
        assert buffers in (1, 2, 4)
        assert 0 < frames <= 1024
        for buffer, level in zip((self.dry_left, self.dry_right, self.cue_left, self.cue_right), levels):
            put(buffer, *([level] * frames))
        for buffer in (self.main_left, self.main_right, self.phones_left, self.phones_right):
            arm.mem_write(buffer, bytes(frames * 4))
        self.recording = None
        arm.mem_write(self.engine + 0x184, b"\x01")
        arm.mem_write(stack, bytes(0x100))
        put(self.clock, 0, 0)
        put(self.engine + 0x18C, self.phones_left, self.phones_right)
        put(stack + 0x24, self.phones_left, self.main_left, self.main_right, buffers)
        put(stack + 0x5C, self.cue_right, self.cue_left, self.dry_right)
        put(stack + 0x70, self.dry_left)
        put(stack + 0x88, self.phones_right)
        for register, value in (
            (UC_ARM_REG_SP, stack), (UC_ARM_REG_R6, self.engine), (UC_ARM_REG_SL, self.clock),
            (UC_ARM_REG_R7, stack + 0x80), (UC_ARM_REG_R8, frames), (UC_ARM_REG_R5, self.phones_right),
        ):
            arm.reg_write(register, value)
        arm.emu_start(0x16EA81, 0x16EBC4, count=2000 * frames)
        assert arm.reg_read(UC_ARM_REG_PC) == 0x16EBC4
        rendered = (
            unpack(f"<{frames}i", arm.mem_read(buffer, frames * 4))
            for buffer in (self.main_left, self.main_right, self.phones_left, self.phones_right)
        )
        assert self.recording == ((levels[0],) * frames, (levels[1],) * frames)
        return tuple(rendered)


if __name__ == "__main__":
    bus = OutputBuses()
    positions = (0, 0.25, 0.5, 0.75, 1)
    for master, monitor, blend in product(positions, repeat=3):
        bus.controls(master, monitor, blend, reset=True)
        audio = bus.render_output(64)
        cue_mix = min(1, 2 * (1 - blend))
        main_mix = min(1, 2 * blend)
        expected_left = round(monitor * (main_mix * (1 << 19) + cue_mix * (1 << 17)))
        expected = (round(master * (1 << 19)), round(master * (1 << 18)), expected_left, expected_left // 2)
        assert all(row == (target,) * 64 for row, target in zip(audio, expected)), (master, monitor, blend, expected)
    print(f"{len(positions)**3} archived software output settings passed, including the pre-master recording tap.")
    for frames, master_end, phones_end in ((64, 371, 302047), (128, 350, 314323), (256, 340, 321002), (512, 335, 324119)):
        bus.controls(1, 1, 0, reset=True)
        bus.render_output(frames)
        bus.controls(0, 0.5, 0.5)
        master, _, phones, _ = bus.render_output(frames)
        points = (0, frames // 2, frames - 1)
        assert tuple(master[i] for i in points) == (524288, 13169, master_end)
        assert tuple(phones[i] for i in points) == (131402, 101931, phones_end)
        held = bus.render_output(frames)
        assert tuple(channel[0] for channel in held) == (0, 0, 327680, 163840)
    print("Four combined output moves passed.")
    levels = (40000, -60000, 8000, -12000)
    for frames, blend in product((32, 64, 128, 256), (0, 0.5, 1)):
        bus.controls(1, 1, blend, reset=True)
        split = bus.render_output(frames, levels=levels)
        stereo = bus.render_output(frames, levels=levels, buffers=1)
        split_mono = bus.render_output(frames, levels=levels, buffers=2)
        returned = bus.render_output(frames, levels=levels)
        assert stereo[0] == split_mono[0] == (sum(levels[:2]) // 2,) * frames
        assert not any(stereo[1])
        expected_phones = tuple((left + right) // 2 for left, right in zip(split[2], split[3]))
        assert split_mono[1] == expected_phones
        assert returned == split
    print("Twelve stereo split, master mono, split mono and stereo split sequences passed.")
