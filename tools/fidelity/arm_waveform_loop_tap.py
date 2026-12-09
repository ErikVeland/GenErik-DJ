"""Trace TDJ1's ordinary two-touch waveform releases and Loop Off dispatch."""

from itertools import product
import json
from struct import pack, unpack

from unicorn.arm_const import (
    UC_ARM_REG_FP, UC_ARM_REG_PC, UC_ARM_REG_R4, UC_ARM_REG_R5, UC_ARM_REG_R6, UC_ARM_REG_R8, UC_ARM_REG_SL,
    UC_ARM_REG_SP,
)

from arm_grid_tap_release import float_word
from arm_grid_tap_write import call, clear_message, conversions, ret, skip_host_runtime, words
from arm_hotcue_launch import arm, get, put, regs, root, sentinel, stack


def stop(cpu, _address, _size, _context):
    cpu.reg_write(UC_ARM_REG_PC, sentinel)


def time_words(value):
    return unpack("<II", pack("<d", value))


def sequence(first, first_window, spread, movement, hold, other_contact):
    arm.mem_write(root, bytes(0x8000))
    deck, wave, table, guide, receiver, point, controller = (root + i * 0x800 for i in range(1, 8))
    identify, publish, origin, extent, guide_edge, lp, native_player, clock, context, reply = (
        root + i * 0x100 for i in range(0x68, 0x72)
    )
    put(deck, table)
    put(table + 0x54, identify | 1)
    put(deck + 0x10C, wave)
    put(deck + 0x468, guide)
    put(deck + 0xD0, receiver)
    put(receiver, table + 0x100)
    put(table + 0x108, publish | 1)
    put(wave, table + 0x200)
    put(table + 0x218, origin | 1, 0, extent | 1)
    put(wave + 0xF0, *words(80_000_000), float_word(0.5))
    put(wave + 0x100, *words(10_000), *words(5_000_000))
    put(wave + 0x1C4, float_word(1))
    put(guide + 0x100, table + 0x300)
    put(table + 0x300, table + 0x310)
    put(table + 0x328, guide_edge | 1)
    put(controller, native_player)
    put(controller + 8, 2, 1)
    arm.mem_write(native_player + 0x14, b"\1\1\0")
    put(context, clock, *words(18_000))

    packets, requests = [], []
    time = 10.0

    def bridge(cpu, address, _size, _context):
        if address == identify:
            cpu.reg_write(regs[0], 2)
        elif address == publish:
            packets.append(bytes(cpu.mem_read(cpu.reg_read(regs[1]), 0xCC)))
        elif address == extent:
            cpu.reg_write(regs[0], float_word(800))
        elif address == 0x3A4F70:
            for register, value in zip(regs, time_words(time)):
                cpu.reg_write(register, value)
        else:
            put(cpu.reg_read(regs[0]), 0, 0)
        ret(cpu)

    patches = {**conversions, 0x5D0F9C: clear_message, 0xF5360: stop, 0xF5D94: stop, 0xEDDA0: stop}
    patches.update({address: bridge for address in (identify, publish, origin, extent, guide_edge, 0x3A4F70)})

    put(deck + 0x16C, 7, float_word(240), 0, float_word(240), 0)
    put(deck + 0x1AC, *words(79_000_000), *words(79_000_000))
    # The first-contact timer is still active if the second finger joins in time.
    if spread <= first_window:
        put(deck + 0x344, *time_words(10 + first_window))
    time += spread
    put(point, float_word(560), 0)
    low, high = words(81_000_000)
    for register, value in ((UC_ARM_REG_R5, point), (UC_ARM_REG_R6, deck), (UC_ARM_REG_FP, 9),
                            (UC_ARM_REG_SL, low), (UC_ARM_REG_R8, high)):
        arm.reg_write(register, value)
    call(0xF51B6, patches=patches)
    joined = [packet[0] for packet in packets]
    assert joined == [0x8C]
    put(deck + 0x178, float_word(240 + movement))
    put(deck + 0x1CC, float_word(560 + movement))
    packets.clear()
    call(0xF6590, deck, patches=patches)
    moved = [packet[0] for packet in packets]

    time += hold
    packets.clear()
    for register, value in ((UC_ARM_REG_R4, deck), (UC_ARM_REG_R5, deck + 0x1C0),
                            (UC_ARM_REG_R6, deck + 0x354), (UC_ARM_REG_SL, deck + 0x16C)):
        arm.reg_write(register, value)
    call(0xEDD00, patches=patches)
    timer = [packet[0] for packet in packets]

    def lift(contact):
        packets.clear()
        put(point, float_word(560 if contact == 9 else 240), 0)
        put(stack, point, contact)
        call(0xF5720, deck, wave, *words(80_000_000), patches=patches)
        return list(packets)

    foreign = lift(33) if other_contact else []
    initial = lift(first)
    survivor = get(deck + 0x16C)[0]
    assert survivor == (9 if first == 7 else 7)
    follow = lift(survivor)
    assert [packet[0] for packet in foreign] in ([], [0x92])
    first_events = [packet[0] for packet in initial]
    later_events = [packet[0] for packet in follow]
    assert first_events[0] == 0x92 and later_events[0] == 0x92 and 0x96 not in later_events
    expected = 0x96 if spread <= first_window and hold <= 0.108 and abs(movement) <= 16 else 0x95
    assert first_events[1:] == [expected], (first, spread, movement, hold, first_events, timer)

    def release(cpu, _address, _size, _context):
        assert get(cpu.reg_read(UC_ARM_REG_SP))[0] == 0
        requests.append([cpu.reg_read(reg) for reg in regs])
        stop(cpu, _address, _size, _context)

    if expected == 0x96:
        dispatch = {
            0x183100: release, 0x5D045C: skip_host_runtime, 0x5D047C: skip_host_runtime,
        }
        for packet in initial:
            arm.mem_write(lp, packet)
            call(0x2A710, controller, lp, context, reply, patches=dispatch)
        assert requests == [[native_player, clock, 18_000, 0]]
        # Loop Off switches the controller to normal playback and retains the survivor ID.
        put(controller + 8, 1, 2)
        put(controller + 0xA8, survivor)
        arm.mem_write(controller + 0xE9, b"\1")
        for packet in follow:
            arm.mem_write(lp, packet)
            call(0x2A710, controller, lp, context, reply, patches=dispatch)
        assert arm.mem_read(controller + 0xE9, 1) == b"\0"
        assert len(requests) == 1
    return dict(first=first, first_window=first_window, spread=spread, movement=movement, hold=hold,
                other_contact=other_contact,
                joined=joined, moved=moved, timer=timer, first_events=first_events,
                later_events=later_events, loop_off=bool(requests))


if __name__ == "__main__":
    for args in product((7, 9), (0.06, 0.09), (0.02, 0.062, 0.089, 0.12), (-17, -16, 0, 16, 17),
                        (0.04, 0.106, 0.110), (False, True)):
        print(json.dumps(sequence(*args)), flush=True)
