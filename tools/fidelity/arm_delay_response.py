"""Measure the original Delay clock, wet gain and feedback with an isolated impulse."""

from itertools import product
from math import cos, pi, sin
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R6, UC_ARM_REG_SP

from arm_channel_filter import float_word
from arm_delay_release import FixedDelay
from arm_hotcue_launch import arm, get, pair, regs, sentinel, stack


def floatdidf(cpu, _address, _size, _data):
    integer = pair(*(cpu.reg_read(reg) for reg in regs[:2]))
    words = unpack("<II", pack("<d", float(integer)))
    for register, word in zip(regs, words):
        cpu.reg_write(register, word)
    cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))


def clock_position(cpu, _address, _size, _data):
    # Supply the current grid tick. Only the period calculation consumes tempo.
    cpu.reg_write(regs[0], 4096)
    cpu.reg_write(regs[1], 0)
    cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))


def clock_period(bpm):
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_R6, float_word(bpm))
    arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
    # Stop at the mixer handoff and read the bar length passed to the four slots.
    arm.emu_start(0x3E6B9, 0x3E712, count=4000)
    assert arm.reg_read(UC_ARM_REG_PC) == 0x3E712
    low, high = arm.reg_read(regs[3]), get(stack)[0]
    return unpack("<d", pack("<II", low, high))[0]


def feedback_filter():
    angle = 2 * pi * 100 / 44_100
    alpha, cosine = sin(angle) / 2, cos(angle)
    a0 = 1 + alpha
    b0 = (1 + cosine) / (2 * a0)
    return b0, -2 * b0, b0, (2 * cosine) / a0, -(1 - alpha) / a0


amplitude = 1 << 22
impulse_frame = 1024
block = 256


def response(effect, distance, repeats, change_after=None):
    rendered = []
    end = impulse_frame + distance * repeats + 64
    for start in range(0, end, block):
        signal = [0] * block
        if start == impulse_frame:
            signal[0] = amplitude
        if change_after is not None and start == change_after[0]:
            effect.set_period(change_after[1])
        rendered.extend(effect.render(signal))
    return rendered


if __name__ == "__main__":
    delay = FixedDelay()
    arm.hook_add(UC_HOOK_CODE, floatdidf, begin=0x5D054C, end=0x5D054C)
    arm.hook_add(UC_HOOK_CODE, clock_position, begin=0x173748, end=0x173748)
    expected_filter = feedback_filter()
    cases = 0
    for bpm in (24, 60, 120, 127.25, 180):
        period = clock_period(bpm)
        assert period == int(240 / bpm * 44_100), (bpm, period)
        for x, y in product((0, 0.5, 1), (0, 0.45, 1)):
            distance = delay.start(x, y, period)
            assert distance == min(65_536, int(period) * 3 // 16)
            feedback = get(delay.effect + 0x54)[0] & 65535
            assert feedback == int(3276 + x * (26213 - 3276))
            coefficients = unpack("<5i", arm.mem_read(delay.effect + 0x64, 20))
            assert all(abs(observed / (1 << 24) - expected) < 1e-7
                       for observed, expected in zip(coefficients, expected_filter))
            audio = response(delay, distance, 3)
            first = impulse_frame + distance
            second = first + distance
            third = second + distance
            assert audio[impulse_frame] == amplitude
            assert not any(audio[impulse_frame + 1:first])
            assert abs(audio[first] - amplitude * y) < 150
            assert not any(audio[first + 1:second])
            second_gain = amplitude * y * feedback / 32768
            assert abs(audio[second] - second_gain * expected_filter[0]) < 150
            assert abs(audio[second + 1] - second_gain *
                       (expected_filter[1] + expected_filter[3] * expected_filter[0])) < 150
            # Check the third onset above the fixed-point filter's idle offset.
            expected = second_gain * (feedback / 32768) * expected_filter[0] ** 2
            assert abs(audio[third] - audio[third - 1] - expected) < 150
            cases += 1

    for start_bpm, end_bpm in ((120, 180), (180, 120)):
        original = delay.start(0.5, 1, clock_period(start_bpm))
        period = clock_period(end_bpm)
        distance = int(period) * 3 // 16
        audio = response(delay, max(original, distance), 1, change_after=(4096, period))
        first = impulse_frame + distance
        assert audio[first] == amplitude
        assert not any(audio[impulse_frame + 1:first])
        assert audio[impulse_frame + original] == 0
        cases += 1

    print(f"{cases} archived Delay responses passed. Timing is 3/16 of the bar, capped at 65536 frames at 44.1 kHz.")
    print("X sets Q15 feedback from 3276 to 26213. Y sets the wet gain. A 100 Hz high-pass shapes feedback only.")
    print("A clock update moves the existing ring read to the new distance at the next render.")
