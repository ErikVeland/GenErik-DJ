"""Replay the archived channel-volume command and render the master output."""

from itertools import product
from math import floor, log10
from struct import unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import ChannelFilter, as_float, float_word
from arm_hotcue_launch import arm, get, put, regs, root, stack


class ChannelVolume:
    mixer = root + 0x1800
    queue = root + 0x2800
    master = root + 0x3800
    left, right, master_left, master_right = range(root + 0x4000, root + 0x8000, 0x1000)
    unity = 1 << 24
    call = staticmethod(ChannelFilter.call)

    def __init__(self):
        for address in (0x5D0F7C, 0x32C02C, 0x5D04CC):
            arm.hook_add(UC_HOOK_CODE, self.system_call, begin=address, end=address)

    def system_call(self, cpu, address, _size, _data):
        r0, r1, r2, r3 = (cpu.reg_read(register) for register in regs)
        if address == 0x5D0F7C:
            assert r2 == 0x44
            cpu.mem_write(r0, bytes(cpu.mem_read(r1, r2)))
        elif address == 0x32C02C:
            assert r0 == self.mixer + 0x48
            put(r0, get(r0)[0] + 1)
        else:
            numerator = (r1 << 32) | r0
            if r1 & (1 << 31):
                numerator -= 1 << 64
            denominator = (r3 << 32) | r2
            assert denominator > 0
            magnitude = abs(numerator) // denominator
            result = -magnitude if numerator < 0 else magnitude
            cpu.reg_write(regs[0], result & 0xFFFFFFFF)
            cpu.reg_write(regs[1], (result >> 32) & 0xFFFFFFFF)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def reset(self):
        arm.mem_write(self.mixer, bytes(0x100))
        put(self.mixer + 4, self.left, self.right, self.unity, self.unity)
        put(self.mixer + 0x44, self.queue, 0, 0)
        put(self.master + 4, self.master_left, self.master_right)

    def set_position(self, volume, cross_gain):
        arm.mem_write(self.queue, bytes(0x44))
        put(self.queue, 6)
        put(self.queue + 0x38, float_word(volume), float_word(cross_gain), float_word(1))
        put(self.mixer + 0x48, 0, 1)
        self.call(0x1719C8, self.mixer)
        assert get(self.mixer + 0x48, 2) == (1, 1)
        return get(self.mixer + 0x10)[0] / self.unity

    def render(self, frames):
        assert 0 < frames <= 1024
        for output in (self.right, self.master_left, self.master_right):
            arm.mem_write(output, bytes(frames * 4))
        put(self.left, *([self.unity // 8] * frames))
        put(stack, 0)
        self.call(0x171D52, self.mixer, self.master, 0, frames, count=1000 * frames)
        assert not any(arm.mem_read(self.master_right, frames * 4))
        return unpack(f"<{frames}i", arm.mem_read(self.master_left, frames * 4))


def expected_gain(volume, cross):
    return (0.25 * volume + 0.75 * volume**2) * cross


def replay_motion(replay):
    tested = 0
    positions = (
        ((1, 1), (0, 1)), ((0, 1), (1, 1)), ((0.25, 1), (0.75, 1)), ((0.75, 1), (0.25, 1)),
        ((0.5, 1), (0.75, 0.5)), ((1, 0.5), (0, 1)), ((1, 1), (1, 0)), ((1, 0), (1, 1)),
    )
    for frames, (start, end) in product((64, 128, 256, 512), positions):
        replay.reset()
        old_gain = replay.set_position(*start)
        replay.render(frames)
        new_gain = replay.set_position(*end)
        actual = replay.render(frames)
        start_db = max(-64, 20 * log10(max(1, floor(old_gain * 2048)) / 2048))
        end_db = max(-64, 20 * log10(max(1, floor(new_gain * 2048)) / 2048))
        for index, sample in enumerate(actual):
            db = start_db + (end_db - start_db) * index / frames
            expected = int(10 ** (floor(db * 64) / 1280) * replay.unity / 8)
            # The archive truncates the Q25 dB step before it applies the table.
            assert abs(expected - sample) < 4, (frames, start, end, index, expected, sample)
        held = replay.render(frames)
        assert held == (int(new_gain * replay.unity / 8 + 0.5),) * frames
        tested += 1
    print(f"{tested} archived volume transitions passed.")


if __name__ == "__main__":
    replay = ChannelVolume()
    maximum_error = 0
    positions = tuple(i / 32 for i in range(33))
    cross_gains = (0, 0.02, 0.1, 0.25, 0.5, 1)
    for volume, cross in product(positions, cross_gains):
        replay.reset()
        target = replay.set_position(volume, cross)
        expected = expected_gain(volume, as_float(float_word(cross)))
        maximum_error = max(maximum_error, abs(target - expected))
        assert abs(target - expected) < 1e-7, (volume, cross, target, expected)
        replay.render(128)
        rendered = replay.render(128)
        assert rendered == (int(target * replay.unity / 8 + 0.5),) * 128
    print(f"{len(positions) * len(cross_gains)} positions passed. Largest target error {maximum_error:.9g}.")
    for volume in (0, .25, .5, .75, 1):
        replay.reset()
        print(f"{volume:.2f} channel position, {replay.set_position(volume, 1):.9f} master gain")
    replay_motion(replay)
