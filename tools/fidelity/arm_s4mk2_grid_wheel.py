"""Replay TDJ1 grid-wheel phase accumulation and the grid-write query."""

from itertools import product
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_grid_tap_record import write_record
from arm_grid_tap_write import call, clear_message, engine_route, output, write_origin
from arm_hotcue_launch import arm, get, pair, put, regs
from arm_scratch_release_cache import double_words, words
from compare_key_lock import ArchiveStretch


def replay(archive):
    controller, deck, message, reply, field = (
        archive.allocate(size) for size in (0x200, 0x400, 0xCC, 0xCC, 8)
    )
    put(controller, deck)
    put(deck + 8, 2)
    cursor = 27_500_000
    put(controller + 0x2C, cursor, 0)
    archive.imports[0x5D054C] = lambda low, high, *_: double_words(pair(low, high))
    archive.imports[0x5D01CC] = archive.runtime_noop
    reads = []

    def empty_voice_list(cpu, _address, _size, _context):
        _, result = (cpu.reg_read(reg) for reg in regs[:2])
        put(result + 4, 0, 0, 0)
        reads.append("voices")
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hook = arm.hook_add(UC_HOOK_CODE, empty_voice_list, begin=0x17F2B4, end=0x17F2B4)

    def step(kind):
        archive.call(0x32D2E2, message, kind)
        archive.call(0x32D2D0, reply)

    def dispatch():
        archive.call(0x32648, controller, message, 0, reply)
        return get(reply)[0]

    def wheel(ticks, held):
        step(0xB1)
        archive.call(0x32D326, message, 0x0D, ticks)
        archive.call(0x32DACA, message, 0x3A, held)
        assert dispatch() == 0
        return pair(*get(controller + 0x48, 2))

    def float32(value):
        return unpack("<f", pack("<f", value))[0]

    def verify_turns():
        for locked, initial in product((0, 1), (0, -25001, 25001)):
            arm.mem_write(controller + 0xBD, bytes((locked,)))
            put(controller + 0x48, *words(initial))
            expected = initial
            for ticks, held in ((1, 0), (1, 1), (-3, 0), (-2, 1), (511, 1), (-512, 0)):
                reads.clear()
                if not locked:
                    delta = float32(float32(ticks / 200) / (7.5 if held else 15))
                    expected = int((expected / 10_000_000 + delta) * 10_000_000)
                assert wheel(ticks, held) == expected
                assert len(reads) == int(not locked)
                assert get(controller + 0x2C, 2) == (cursor, 0)
        print("36 signed wheel cases passed for held, released and locked grid mode.")

    def verify_writes():
        for locked, inhibited, offset in product((0, 1), (0, 1), (99999, 100000, 100001, -100001)):
            arm.mem_write(controller + 0xBD, bytes((locked,)))
            arm.mem_write(controller + 0xC8, bytes((inhibited,)))
            put(controller + 0x48, *words(offset))
            step(0x7E)
            if locked or inhibited or abs(offset) <= 100000:
                assert dispatch() == 0
                assert pair(*get(controller + 0x48, 2)) == offset
                continue
            assert dispatch() == 0x37
            archive.call(0x32DC90, reply, 0x1A, field)
            assert arm.reg_read(regs[0]) == 1 and pair(*get(field, 2)) == offset
            archive.call(0x32DBF6, reply, 0x13, field)
            assert arm.reg_read(regs[0]) == 1 and get(field)[0] & 0xFF == 1
            assert get(controller + 0x48, 2) == (0, 0)
        print("16 grid-write query cases passed, including the strict 10 ms threshold.")

    def verify_poll():
        timer, sink, vtable, receive = (archive.allocate(size) for size in (0x600, 4, 0x20, 4))
        mode_bits, led_rows, led_values, cue_levels, display = (
            archive.allocate(size) for size in (4, 24, 8, 32, 32)
        )
        put(timer + 0x80, sink)
        put(sink, vtable)
        put(vtable + 0x18, receive | 1)
        put(timer + 0x438, mode_bits)
        put(timer + 0x450, led_rows)
        put(led_rows, led_values)
        put(led_rows + 12, led_values + 4)
        put(timer + 0x468, cue_levels)
        put(timer + 0x4A4, display)
        clock = 0.0
        packets = []

        def bridge(cpu, address, _size, _context):
            if address == 0x3A4F70:
                for reg, word in zip(regs, double_words(clock)):
                    cpu.reg_write(reg, word)
            elif address == receive:
                packets.append(bytes(cpu.mem_read(cpu.reg_read(regs[1]), 0xCC)))
            else:
                cpu.reg_write(regs[0], 0)
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

        hooks = [
            arm.hook_add(UC_HOOK_CODE, bridge, begin=address, end=address)
            for address in (receive, 0x3A4F70, 0x15D5DA, 0x148818, 0x148CB4, 0x15C0E0, 0x148886)
        ]
        try:
            archive.call(0x1547CC, timer)
            assert not packets
            for side in (0, 1):
                feedback = timer + 0x90 + side * 0x1B8 + 0x159
                for clock, active, expected in (
                    (0.0, True, False), (2.0, True, False), (2.125, True, True),
                    (4.125, True, False), (4.25, True, True), (4.5, False, False),
                    (6.75, True, False), (8.75, True, False), (8.875, True, True),
                    (9.0, False, False),
                ):
                    arm.mem_write(feedback, bytes((int(active),)))
                    archive.call(0x1547CC, timer)
                    assert len(packets) == int(expected), (side, clock, active)
                    if expected:
                        arm.mem_write(message, packets.pop())
                        assert get(message)[0] == 0x7E
                        archive.call(0x32D996, message, 2, field)
                        assert arm.reg_read(regs[0]) == 1 and get(field)[0] == side
        finally:
            for timer_hook in hooks:
                arm.hook_del(timer_hook)
        print("20 accessory polls passed, including the strict two-second interval and reset on exit.")

    def verify_exit_writes():
        notices, clock, context = (archive.allocate(size) for size in (0x20, 0x80, 12))
        put(deck, 0x7A2B70, 0, 2)
        put(context, clock, 0, 0)
        archive.imports[0x5D01EC] = archive.allocate

        def bridge(cpu, address, _size, _context):
            target = 0x2A5C9 if address == 0x2A4D8 else cpu.reg_read(UC_ARM_REG_LR)
            cpu.reg_write(UC_ARM_REG_PC, target)

        hooks = [
            arm.hook_add(UC_HOOK_CODE, bridge, begin=address, end=address)
            for address in (0x2A4D8, 0x3A136A, 0x3A1752, 0x3B26B0)
        ]
        try:
            for offset, prior_mode, periodic_first, locked in product(
                (0, 3333, -3333, 100000, -100000, 140001, -140001), (1, 5), (False, True), (False, True)
            ):
                put(controller + 8, 10, prior_mode)
                put(controller + 0x14, notices, notices, notices + 0x20)
                put(controller + 0x2C, cursor, 0)
                put(controller + 0x48, *words(offset))
                arm.mem_write(controller + 0xBD, bytes((locked,)))
                arm.mem_write(controller + 0xC8, bytes(1))
                if periodic_first:
                    step(0x7E)
                    if not locked and abs(offset) > 100000:
                        assert dispatch() == 0x37
                        added = wheel(1, 0)
                        assert added == 3333
                        expected = added
                    else:
                        assert dispatch() == 0
                        expected = offset
                else:
                    expected = offset
                step(0x9E)
                archive.call(0x2A710, controller, message, context, reply)
                assert get(controller + 8)[0] == prior_mode
                assert get(controller + 0x2C, 2) == (cursor, 0)
                assert get(reply)[0] == 0x37
                put(field, 0, 0)
                archive.call(0x32DC90, reply, 0x1A, field)
                assert arm.reg_read(regs[0]) == int(expected != 0)
                assert pair(*get(field, 2)) == expected
                archive.call(0x32DBF6, reply, 0x13, field)
                assert arm.reg_read(regs[0]) == 0
        finally:
            for exit_hook in hooks:
                arm.hook_del(exit_hook)
        print("56 grid exits passed with lock on and off, including signed residuals below the periodic threshold.")

    try:
        verify_turns()
        verify_writes()
        verify_poll()
        verify_exit_writes()
    finally:
        arm.hook_del(hook)


if __name__ == "__main__":
    for offset, rate in product((-100001, 100001), (44_100, 48_000)):
        expected = ((20_000_000 + offset) * rate + 5_000_000) // 10_000_000
        assert write_origin(20_000_000, offset, rate) == expected
    print("4 grid-origin writes preserved the signed offset at 44.1 and 48 kHz.")
    for offset, periodic in product((-140001, -3333, 3333, 140001), (False, True)):
        if periodic and abs(offset) <= 100000:
            continue
        call(0x32D302, output, 0x37, 2, patches={0x5D0F9C: clear_message})
        call(0x32D5F4, output, 0x1A, *words(offset))
        if periodic:
            call(0x32DACA, output, 0x13, 1)
        assert engine_route() == {"worker": "signed interval", "deck": 2, "argument": offset}
    print("6 periodic and exit write packets reached the same signed engine worker.")
    for offset, expected in ((3333, 44_115), (-3333, 44_085), (140000, 44_717)):
        assert write_record(120, 44_100, -1, offset) == expected
    print("3 signed exit offsets reached the expected 44.1 kHz saved origin.")
    archive = ArchiveStretch([])
    try:
        replay(archive)
    finally:
        archive.accelerate.close()
