"""Replay the TDJ1 Beat Fix pinch scale and midpoint at the waveform writer."""

from itertools import product
import json
from struct import pack, unpack

from arm_grid_phase_release import stop
from arm_grid_tap_release import f32, float_word
from arm_grid_tap_write import call, conversions, ret, words
from arm_hotcue_launch import arm, get, pair, put, regs, root, stack
from unicorn.arm_const import UC_ARM_REG_R4


def preview(width, sources, points):
    arm.mem_write(root, bytes(0x8000))
    control = root + 0x1000
    wave = root + 0x2000
    left_time, right_time, left_touch, right_touch, immediate = range(root + 0x3000, root + 0x3050, 0x10)
    put(control, wave)
    put(control + 0x90, 3)
    put(wave + 0xFC, root + 0x4000)
    put(wave + 0x1C4, float_word(1))
    first_guide = f32(f32(155 / 936) * f32(width))
    last_guide = f32(f32(779 / 936) * f32(width))
    guide_width = float_word(last_guide - first_guide)
    call(0xE5148, wave, *words(9_600_000), guide_width, patches=conversions)
    maximum = arm.reg_read(regs[0])
    call(0xE5148, wave, *words(60_000_000), guide_width, patches=conversions)
    minimum = arm.reg_read(regs[0])
    call(0xE58BE, wave, minimum, maximum)

    put(left_time, *words(sources[0]))
    put(right_time, *words(sources[1]))
    put(left_touch, float_word(points[0]))
    put(right_touch, float_word(points[1]))
    put(immediate, 0)
    put(stack, right_touch, immediate)
    result = []

    def pivot(cpu, _address, _size, _data):
        put(cpu.reg_read(regs[0]), float_word(width / 2), 0)
        ret(cpu)

    def capture(cpu, address, size, data):
        center = pair(*get(wave + 0xF0, 2))
        step = pair(*get(wave + 0x100, 2))
        result.append([center, step])
        stop(cpu, address, size, data)

    call(0xF7560, control, left_time, right_time, left_touch, patches={**conversions, 0xE4CF8: pivot, 0xE1AA4: capture})
    assert len(result) == 1
    deck = root + 0x5000
    put(deck + 0x10C, wave)
    arm.reg_write(UC_ARM_REG_R4, deck)

    def guide(cpu, address, _size, _data):
        cpu.reg_write(regs[0], float_word(first_guide if address == 0x9CA94 else last_guide))
        ret(cpu)

    call(0xF698E, patches={**conversions, 0x9CA94: guide, 0x9CAAC: guide, 0xF69E8: stop})
    result[0].append(unpack("<f", pack("<I", get(stack + 0x14)[0]))[0])
    return result[0]


def main():
    results = []
    for width, start_seconds, center, first, last in product(
        (600, 800, 936, 1120), (1.5, 3, 6), (-10_000_000, 40_000_000, 90_000_000),
        ((0.11, 0.82), (0.3, 0.6), (0.45, 0.55), (0.5, 0.5001)),
        ((0.01, 0.98), (0.22, 0.66), (0.66, 0.22), (0.35, 0.4), (0.47, 0.47)),
    ):
        step = int(start_seconds * 10_000_000 / width)
        original = [center + int(f32(f32(point * width) - f32(width / 2))) * step for point in first]
        result = preview(width, original, [point * width for point in last])
        results.append([width, start_seconds, center, first, last, *result])
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
