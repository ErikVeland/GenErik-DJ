"""Replay TDJ1's grid record update on stopped and playing voices."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_grid_tap_record import float_word, write_record
from arm_grid_tap_write import call, clear_message, conversions, ret, words
from arm_hotcue_launch import arm, deck, get, pair, put, regs, root, stack, voice, voices


def poll_grid(active, locked, ticks):
    controller, message, reply, field = (root + offset for offset in (0x7200, 0x7400, 0x7500, 0x7600))
    arm.mem_write(controller, bytes(0x200))
    put(controller, deck)
    put(controller + 0x2C, 25_000_000, 0)
    arm.mem_write(controller + 0xBD, bytes((locked,)))

    def bridge(cpu, address, _size, _context):
        r0, r1 = (cpu.reg_read(reg) for reg in regs[:2])
        if address == 0x17A9B8:
            put(r0, 0, 0)
        elif address == 0x17F2B4:
            put(r1 + 4, 0, 0, 0)
        ret(cpu)

    hooks = {address: bridge for address in (0x5D045C, 0x5D047C, 0x17A9B8, 0x17F2B4)}
    call(0x32D2E2, message, 0xB1, patches={0x5D0F9C: clear_message})
    call(0x32D326, message, 0x0D, ticks)
    call(0x32DACA, message, 0x3A, 1)
    call(0x32D2D0, reply, patches={0x5D0F9C: clear_message})
    call(0x32648, controller, message, 0, reply, patches={**conversions, **hooks})
    offset = pair(*get(controller + 0x48, 2))
    assert offset == (0 if locked else ticks // 64 * 426666), (active, locked, ticks, offset)
    call(0x32D2E2, message, 0x7E, patches={0x5D0F9C: clear_message})
    call(0x32648, controller, message, 0, reply, patches={**conversions, **hooks})
    assert get(reply)[0] == (0 if locked else 0x37)
    if not locked:
        call(0x32DC90, reply, 0x1A, field)
        assert arm.reg_read(regs[0]) == 1 and pair(*get(field, 2)) == offset


def update(active, synced, loop, origin, direction):
    record, clock = root + 0x7000, root + 0x7100
    arm.mem_write(root, bytes(0x8000))
    put(deck, 0x7A2B70, 0, 2, 0, 1)
    put(deck + 0x30, voices, voices + 4)
    put(voices, voice)
    put(voice + 0xC, 3, 5)
    put(record, 3, 5, float_word(120), 0, 88_200, 0, origin, 0)
    arm.mem_write(deck + 0x14, bytes((synced, loop)))
    arm.mem_write(deck + 0xC1, bytes((active,)))
    arm.mem_write(voice + 0x4C, bytes((active,)))
    call(0x17F274, deck)
    assert arm.reg_read(regs[0]) == active
    poll_grid(active, 0, direction * 64)
    poll_grid(active, 1, direction * 64)
    live_position = 171_000
    events = []

    def bridge(cpu, address, _size, _context):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x173830:
            cpu.reg_write(regs[0], float_word(120))
        elif address == 0x17597E:
            assert get(voice + 0xBC, 2) == (3, 5)
            assert get(voice + 0xD4, 2) == (origin, 0)
            events.append("voice grid")
            # The native voice has copied the record. Supply the later position conversions below.
            cpu.reg_write(UC_ARM_REG_PC, 0x175BA9)
            return
        elif address == 0x176368:
            put(r0, r2, r3)
        elif address == 0x176C00:
            put(r0, r2, r3)
        elif address == 0x176450:
            assert r0 == voice
            put(r3, *words(live_position))
            events.append("read live position")
        elif address == 0x176E10:
            assert r0 == voice
            events.append("update timing")
        elif address in (0x1791E0, 0x179638):
            assert r0 == voice
            args = get(cpu.reg_read(UC_ARM_REG_SP), 6)
            source = pair(*args[:2] if address == 0x1791E0 else args[4:6])
            events.append(("loop continuation" if address == 0x179638 else "continuation", source))
        ret(cpu)

    hooks = {address: bridge for address in (
        0x173830, 0x17597E, 0x176368, 0x176C00, 0x176450, 0x176E10, 0x1791E0, 0x179638, 0x17DC78,
    )}
    # Use the same signed-update, master and record flags as the engine's record worker.
    put(stack, 0, 1, 1, 0)
    call(0x17ECD0, deck, record, clock, 0, patches={**conversions, **hooks})
    assert arm.reg_read(regs[0]) == 1
    return events


def main():
    for active, synced, loop, offset in product((0, 1), (0, 1), (0, 1), (-426666, 426666)):
        origin = write_record(120, 88_200, -1, offset)
        events = update(active, synced, loop, origin, 1 if offset > 0 else -1)
        assert events.count("voice grid") == 1 and events.count("update timing") == 1, events
        assert events.count("read live position") == active, events
        continuations = [event for event in events if isinstance(event, tuple)]
        assert len(continuations) == active, events
        if active:
            assert continuations[0] == ("loop continuation" if loop else "continuation", 171_000)
        print(active, synced, loop, offset, origin, events)
    print("16 stopped and playing grid updates passed across Sync, loop and signed offsets.")
    print("32 controller polls passed across playback state and grid lock.")


if __name__ == "__main__":
    main()
