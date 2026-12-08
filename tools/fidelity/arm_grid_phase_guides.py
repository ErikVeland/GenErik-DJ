"""Replay the displayed waveform's guide timestamps and phase-release cutoff."""

from itertools import product
import json

from arm_grid_phase_release import release, route, stop, translate
from arm_grid_tap_record import waveform_period
from arm_grid_tap_release import f32, float_word, wave, guide, table, position_fn, width_fn, guide_fn
from arm_grid_tap_write import CLOCK_RATE, call, clear_message, conversions, ret, words
from arm_hotcue_launch import arm, deck, get, pair, put, regs, root, stack
from unicorn.arm_const import UC_ARM_REG_FP, UC_ARM_REG_R4, UC_ARM_REG_R6


def guide_times(center, width, span_ticks, period, *, pinch=False):
    arm.mem_write(root, bytes(0x8000))
    # Supply the displayed position, scale and layout to the release handler.
    put(wave, table)
    put(table + 0x18, position_fn | 1, 0, width_fn | 1)
    put(wave + 0xF0, *words(center), float_word(0.5))
    put(wave + 0x100, *words(int(span_ticks / width)), *words(period))
    put(wave + 0x1C4, float_word(1))
    put(deck + 0x10C, wave)
    put(deck + 0x468, guide)
    put(guide + 0x100, table + 0x200)
    put(table + 0x200, table + 0x210)
    put(table + 0x228, guide_fn | 1)
    right_guide_fn = guide_fn + 0x100
    put(guide + 0x110, table + 0x240)
    put(table + 0x240, table + 0x250)
    put(table + 0x268, right_guide_fn | 1)
    arm.reg_write(UC_ARM_REG_R6, deck)
    result = []

    def geometry(cpu, address, _size, _data):
        if address == width_fn:
            cpu.reg_write(regs[0], float_word(width))
        else:
            fraction = {guide_fn: 155 / 936, right_guide_fn: 779 / 936}.get(address, 0)
            x = f32(fraction) * f32(width)
            put(cpu.reg_read(regs[0]), float_word(x), 0)
        ret(cpu)

    def capture(cpu, address, size, data):
        left = pair(*get(stack + 0x11C, 2))
        right = pair(cpu.reg_read(UC_ARM_REG_FP), cpu.reg_read(UC_ARM_REG_R4))
        result.append((left, right))
        stop(cpu, address, size, data)

    layout = {address: geometry for address in (position_fn, width_fn, guide_fn, right_guide_fn)}
    if pinch:
        call(0x32D302, stack + 0x3C, 0x95, 2, patches={0x5D0F9C: clear_message})
        call(0xF59C4, patches={**layout, 0xF5A06: stop})
        for field in (0x3F, 0x40):
            call(0x32DC90, stack + 0x3C, field, root + 0x6000)
            assert arm.reg_read(regs[0]) == 1
            result.append(pair(*get(root + 0x6000, 2)))
        return tuple(result)
    call(0xF5A30, patches={**conversions, **layout, 0xF5A6E: capture})
    return result[0]


def main():
    results = []
    for width, bpm, visible_beats, center in product(
        (600, 624, 800, 936), (40.17, 110.16, 120, 123.45, 147, 160), (4, 6, 8),
        (-4_287_809, 0, 6_675_000, 6_675_226, 10_000_000, 10_000_226, 20_000_763, 90_000_000, 1_199_093_982),
    ):
        span_ticks = visible_beats * (60 / bpm) * CLOCK_RATE
        period = waveform_period(bpm)
        left, right = guide_times(center, width, span_ticks, period)
        cutoff = 0.15 * width / visible_beats
        distances = (0.75, cutoff - 1.01, cutoff - 0.01, cutoff, cutoff + 0.9, cutoff + 1.01)
        for direction, distance in product((-1, 1), distances):
            end = 320 + direction * distance
            packet = release(320, end, width, span_ticks, center, left, right)
            interval = translate(packet, False)
            name, written_interval = route()
            assert name != "direct" or written_interval == interval
            results.append([width, bpm, visible_beats, center, end, left, right, interval, name])
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
