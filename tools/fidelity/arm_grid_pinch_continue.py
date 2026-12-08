"""Replay Beat Fix pinch lift, a surviving contact move, and its final grid command."""

from itertools import product
import json
from struct import pack, unpack

from arm_grid_phase_release import route, stop, translate
from arm_grid_tap_record import waveform_period, write_record
from arm_grid_tap_release import f32, float_word
from arm_grid_tap_write import CLOCK_RATE, call, clear_message, conversions, ret, words
from arm_hotcue_launch import arm, get, pair, put, regs, root, stack
from unicorn.arm_const import UC_ARM_REG_FP, UC_ARM_REG_R4, UC_ARM_REG_R6, UC_ARM_REG_R8, UC_ARM_REG_SL


def sequence(width, step, center, bpm, contact, moved, first_lift):
    period = waveform_period(bpm)
    arm.mem_write(root, bytes(0x8000))
    deck, wave, table, guide, receiver, point = range(root + 0x1000, root + 0x7000, 0x1000)
    identify, publish, origin, extent, left, right, visible_field = range(root + 0x8000, root + 0x8070, 0x10)
    put(deck, table)
    put(table + 0x54, identify | 1)
    put(deck + 0x10C, wave)
    put(deck + 0x4C0, 10)
    put(deck + 0x468, guide)
    put(deck + 0xD0, receiver)
    put(receiver, table + 0x100)
    put(table + 0x108, publish | 1)
    put(wave, table + 0x200)
    put(table + 0x218, origin | 1, 0, extent | 1)
    put(guide + 0x100, table + 0x300)
    put(table + 0x300, table + 0x310)
    put(table + 0x328, left | 1)
    put(guide + 0x110, table + 0x340)
    put(table + 0x340, table + 0x350)
    put(table + 0x368, right | 1)
    put(wave + 0xF0, *words(center), float_word(0.5))
    put(wave + 0x100, *words(step), *words(period))
    put(wave + 0x1C4, float_word(1))
    put(deck + 0x294, visible_field)
    first_start, first_current, second_start, second_current = contact
    put(deck + 0x16C, 7, float_word(first_start), 0, float_word(first_current), 0)
    put(deck + 0x1C0, 9, float_word(second_start), 0, float_word(second_current), 0)
    arm.mem_write(deck + 0x1BC, bytes([1]))
    packets = []

    def bridge(cpu, address, _size, _data):
        if address == identify:
            cpu.reg_write(regs[0], 2)
        elif address == publish:
            packets.append(bytes(cpu.mem_read(cpu.reg_read(regs[1]), 0xCC)))
        elif address == extent:
            cpu.reg_write(regs[0], float_word(width))
        elif address == 0x3A4F70:
            for register, value in zip(regs, unpack("<II", pack("<d", 10.0))):
                cpu.reg_write(register, value)
        elif address == 0x6DE14:
            cpu.reg_write(regs[0], 0)
        else:
            fraction = {left: 155 / 936, right: 779 / 936}.get(address, 0)
            put(cpu.reg_read(regs[0]), float_word(f32(fraction) * f32(width)), 0)
        ret(cpu)

    patches = {**conversions, 0x5D0F9C: clear_message, 0xF5D94: stop, 0xF5608: stop}
    patches.update({address: bridge for address in (identify, publish, origin, extent, left, right, 0x3A4F70, 0x6DE14)})

    first_lift_id = 7 if first_lift else 9
    put(stack + 4, first_lift_id)
    call(0xF5720, deck, wave, *words(center), patches=patches)
    assert [packet[0] for packet in packets] == [0x92, 0x95]
    packets.clear()
    owner = get(deck + 0x16C)[0]
    following_start = unpack("<f", pack("<I", get(deck + 0x170)[0]))[0]
    if moved is not None:
        put(point, float_word(moved), 0)
        put(stack + 0x14, *words(center))
        for register, value in ((UC_ARM_REG_R4, deck), (UC_ARM_REG_R6, 0), (UC_ARM_REG_R8, point),
                                (UC_ARM_REG_FP, owner), (UC_ARM_REG_SL, wave)):
            arm.reg_write(register, value)
        call(0xF54EE, patches=patches)
        assert [packet[0] for packet in packets] == [0x8E]
    put(stack + 4, owner)
    call(0xF5720, deck, wave, *words(center), patches=patches)
    assert [packet[0] for packet in packets[-2:]] == [0x92, 0x93]
    phase = translate(packets[-1], False)
    route_name, interval = route()
    assert interval is None or interval == phase
    if moved is not None:
        arm.mem_write(root + 0x5000, packets[0])
        call(0x32DC90, root + 0x5000, 0x1A, root + 0x6000)
        assert pair(*get(root + 0x6000, 2)) == phase
    return [following_start, phase, route_name]


def main():
    results = []
    for width, step, bpm, first_lift, points, dx in product(
        (624, 800, 936), (20_000, 25_000), (120, 132.5), (False, True),
        ((0.25, 0.225, 0.75, 0.775), (0.1, 0.225, 0.9, 0.775)), (None, -9.9, 9.9, 22.9),
    ):
        contact = tuple(point * width for point in points)
        survivor = contact[3] if first_lift else contact[1]
        moved = None if dx is None else survivor + dx
        start, interval, name = sequence(width, step, 80_000_000, bpm, contact, moved, first_lift)
        written = write_record(bpm, 352_800, -1, interval) if name == "direct" else None
        results.append([width, step, bpm, first_lift, points, moved, start, interval, name, written])
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
