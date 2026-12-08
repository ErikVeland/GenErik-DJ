"""Replay TDJ1's second Beat Fix contact and its first-lift ownership."""

from itertools import product
import json
from struct import pack, unpack

from arm_grid_phase_release import stop
from arm_grid_pinch_preview import preview
from arm_grid_tap_release import f32, float_word
from arm_grid_tap_write import call, clear_message, ret, words
from arm_hotcue_launch import arm, get, pair, put, regs, root, stack
from unicorn.arm_const import UC_ARM_REG_FP, UC_ARM_REG_R5, UC_ARM_REG_R6, UC_ARM_REG_R8, UC_ARM_REG_SL


def join(width, down, moved, second, original_ticks, current_ticks, incoming_ticks):
    arm.mem_write(root, bytes(0x8000))
    deck, table, point, receiver = range(root + 0x1000, root + 0x5000, 0x1000)
    identify, publish = root + 0x8000, root + 0x8010
    put(deck, table)
    put(table + 0x54, identify | 1)
    put(deck + 0xD0, receiver)
    put(receiver, table + 0x100)
    put(table + 0x108, publish | 1)
    put(deck + 0x16C, 7, float_word(down * width), 0, float_word(moved * width), 0)
    put(deck + 0x1AC, *words(original_ticks), *words(current_ticks))
    put(point, float_word(second * width), 0)
    low, high = words(incoming_ticks)
    for register, value in (
        (UC_ARM_REG_R5, point), (UC_ARM_REG_R6, deck), (UC_ARM_REG_FP, 9),
        (UC_ARM_REG_SL, low), (UC_ARM_REG_R8, high),
    ):
        arm.reg_write(register, value)
    packets = []

    def deck_id(cpu, _address, _size, _data):
        cpu.reg_write(regs[0], 2)
        ret(cpu)

    def packet(cpu, _address, _size, _data):
        packets.append(bytes(cpu.mem_read(cpu.reg_read(regs[1]), 0xCC)))
        ret(cpu)

    call(0xF51B6, patches={0x5D0F9C: clear_message, identify: deck_id, publish: packet, 0xF5360: stop})
    assert len(packets) == 1 and packets[0][0] == 0x8C
    assert get(deck + 0x16C)[0] == 7 and get(deck + 0x1C0)[0] == 9
    return pair(*get(deck + 0x1AC, 2)), pair(*get(deck + 0x200, 2))


def lift(released):
    deck = root + 0x1000
    put(deck + 0x16C, 7, float_word(198), 0, float_word(320), 0)
    put(deck + 0x1C0, 9, float_word(560), 0, float_word(610), 0)
    arm.reg_write(UC_ARM_REG_R6, deck)
    arm.reg_write(UC_ARM_REG_FP, released)
    call(0xF5C50, patches={0xF5D94: stop})
    owner, first, _, current, _ = get(deck + 0x16C, 5)
    assert get(deck + 0x1C0)[0] == 0
    return [released, owner, *unpack("<ff", pack("<II", first, current))]


def main():
    results = []
    for width, seconds, center, points in product(
        (624, 800, 936, 1120), (1.5, 3, 6), (-10_000_000, 40_000_000, 90_000_000),
        ((0.2475, 0.3971, 0.7, 0.3471, 0.77), (0.7525, 0.6029, 0.3, 0.6529, 0.23)),
    ):
        down, moved, second, after_first, after_second = points
        step = int(seconds * 10_000_000 / width)
        # Supply the waveform already on screen, including the completed one-finger motion.
        fractional_tick = -0.25 if center < 0 else 0.25
        displayed = int(center + fractional_tick - (moved - down) * seconds * 10_000_000)

        def time(at, base):
            return base + int(f32(f32(at * width) - f32(width / 2))) * step

        original, current, incoming = time(down, center), time(moved, displayed), time(second, displayed)
        sources = join(width, down, moved, second, original, current, incoming)
        assert sources == (original, incoming)
        result = preview(width, sources, [after_first * width, after_second * width])
        results.append([width, seconds, center, displayed, list(points), original, incoming, *result])
    print(json.dumps({"joins": results, "lift": [lift(7), lift(9)]}, indent=2))


if __name__ == "__main__":
    main()
