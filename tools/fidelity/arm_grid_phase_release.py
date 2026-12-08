"""Replay a TDJ1 phase release through the packet, cutoff and record write."""

from itertools import product
import json

from arm_grid_tap_record import waveform_period, write_record
from arm_grid_tap_release import float_word, wave
from arm_grid_tap_write import CLOCK_RATE, ENGINE_DECK_ID, call, clear_message, conversions, double_bits, output, ret, words
from arm_hotcue_launch import arm, deck, get, pair, put, regs, root, sentinel, stack
from unicorn.arm_const import (
    UC_ARM_REG_D8, UC_ARM_REG_FP, UC_ARM_REG_PC, UC_ARM_REG_R4, UC_ARM_REG_R6, UC_ARM_REG_R7,
    UC_ARM_REG_R8, UC_ARM_REG_SL,
)


def release(start, end, width, span_ticks, touch, left, right):
    arm.mem_write(root, bytes(0x8000))
    layout_wave = wave + 0x400
    table = root + 0x3000
    contact = root + 0x4000
    deck_id = root + 0x8000
    put(deck, table)
    put(table + 0x54, deck_id | 1)
    put(deck + 0x170, float_word(start))
    put(deck + 0x178, float_word(end))
    put(contact + 0xC, 9)
    put(layout_wave + 0x100, *words(int(span_ticks / width)))
    put(layout_wave + 0x1C4, float_word(1))
    put(stack + 0xC, *words(touch))
    put(stack + 0x11C, *words(left))
    right_low, right_high = words(right)
    for register, value in (
        (UC_ARM_REG_R4, right_high), (UC_ARM_REG_FP, right_low), (UC_ARM_REG_R6, deck),
        (UC_ARM_REG_R7, contact), (UC_ARM_REG_R8, layout_wave), (UC_ARM_REG_D8, double_bits(CLOCK_RATE)),
    ):
        arm.reg_write(register, value)

    def identify(cpu, _address, _size, _data):
        cpu.reg_write(regs[0], ENGINE_DECK_ID)
        ret(cpu)

    call(0xF5B84, patches={**conversions, 0x5D0F9C: clear_message, deck_id: identify, 0xF5CEC: stop})
    packet = bytes(arm.mem_read(stack + 0x3C, 0xCC))
    assert packet[0] == 0x93
    return packet


def stop(cpu, _address, _size, _data):
    cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)


def noop(cpu, _address, _size, _data):
    ret(cpu)


def translate(packet, locked):
    arm.mem_write(root, bytes(0x8000))
    put(root, deck)
    put(deck + 8, ENGINE_DECK_ID)
    arm.mem_write(root + 0xBD, bytes((locked,)))
    arm.mem_write(root + 0x5000, packet)
    call(0x32648, root, root + 0x5000, 0, output, patches={0x5D045C: noop, 0x5D047C: noop})
    assert get(output)[0] == (0 if locked else 0x37)
    field = root + 0x6000
    call(0x32DC90, root + 0x5000, 0x1A, field)
    assert arm.reg_read(regs[0]) == 1
    return pair(*get(field, 2))


def route():
    arm.mem_write(stack, bytes(0x1600))
    arm.mem_write(stack + 0x1204, bytes(arm.mem_read(output, 0xCC)))
    for register, value in (
        (UC_ARM_REG_FP, root), (UC_ARM_REG_R8, stack + 0xC88), (UC_ARM_REG_SL, stack + 0x11F4),
    ):
        arm.reg_write(register, value)
    result = []

    def capture(cpu, address, _size, _data):
        if address == 0x5B030:
            engine, selected, low, high = (cpu.reg_read(r) for r in regs)
            assert (engine, selected) == (root, ENGINE_DECK_ID)
            assert all(get(pointer, 2) == (0, 0) for pointer in get(stack + 0xC, 2))
            result.append(("direct", pair(low, high)))
        else:
            result.append(("magnetic" if address == 0x581A8 else "unchanged", None))
        stop(cpu, address, _size, _data)

    call(0x58044, patches={**conversions, **{address: capture for address in (0x5B030, 0x581A8, 0x59638)}})
    return result[0]


def main():
    results = []
    for width, bpm, origin, dx in product(
        (624, 800, 936), (40.17, 110.16, 120, 123.45, 147, 160), (-150, 1, 10_001, 352_800),
        (-45.2, -31, -30.9, -14.8, -7.9, -0.75, 0, 0.75, 7.9, 14.8, 30.9, 31, 45.2),
    ):
        guide_span = 4 * waveform_period(bpm)
        visible_span = 4 * 60 / bpm * CLOCK_RATE
        first = int(origin / 44_100 * CLOCK_RATE)
        packet = release(320, 320 + dx, width, visible_span, first + guide_span // 2, first, first + guide_span)
        interval = translate(packet, False)
        name, written_interval = route()
        written = None
        if name == "direct":
            assert interval == written_interval and interval != 0
            written = write_record(bpm, origin, -1, interval)
            assert written == write_record(bpm, 10_031, origin, interval)
        elif name == "unchanged":
            assert interval == 0
        results.append([width, bpm, origin, dx, name, interval, written])
    translate(packet, True)
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
