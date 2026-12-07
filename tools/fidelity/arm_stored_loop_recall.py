"""Replay the TDJ1 iPad stored-loop pad through the deck and voice handlers."""

from collections import Counter
from itertools import product
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, entries, get, message, pair, put, regs, root, sentinel, stack, voice, voices

controller = entries + 16
cue_list = root + 0x7000
cue = cue_list + 0x100
heap = root + 0x8000
output = root + 0x9000
clock = 19 * beat + 1600
time_per_beat = 5_000_000
old_start, old_end = 2 * beat, 3 * beat


def write_pair(address, value):
    put(address, value, value >> 32)


def call(address, *args):
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
    for register, value in zip(regs, args):
        arm.reg_write(register, value)
    arm.emu_start(address | 1, sentinel, count=12000)
    assert arm.reg_read(UC_ARM_REG_PC) == sentinel


def replay(
    state, playing, sync, flux, active_loop, quantum, slot, start, length, release, promotion=None,
    *, press=0xA4, restored_cue=None, clock_probe=None,
):
    arm.mem_write(root, bytes(0xA000))
    put(root + 0x7F4, entries, entries + 4)
    write_pair(root + 0x804, clock)
    write_pair(root + 0x858, quantum)
    put(root + 0x8EC, 0x71, 0, 0, quantum, 0)
    put(entries, controller)
    put(controller, deck, 0, state)
    put(controller + 0x18, heap + 0x100, heap + 0x200)
    put(controller + 0xD8, -1)
    put(deck, deck + 0x200, heap + 0x240, 1, 1)
    put(deck + 0x20C, 0x17F275, 0x181929)
    put(deck + 0x30, voices, voices + 4)
    put(deck + 0x54, cue_list, cue_list + 4)
    put(voices, voice)
    put(cue_list, cue)
    span = round(length * beat / time_per_beat)
    if restored_cue is None:
        put(cue + 0x14, start, 0, 1, slot, 1, span, 0, length, 0)
    else:
        arm.mem_write(cue, restored_cue)
    arm.mem_write(deck + 0x14, bytes((sync, active_loop, flux)))
    arm.mem_write(deck + 0xBC, bytes((playing,)))
    arm.mem_write(deck + 0xC1, bytes((playing,)))
    arm.mem_write(voice + 0x4C, bytes((playing,)))
    arm.mem_write(voice + 0x144, bytes((active_loop,)))
    put(deck + 0x1C, old_start, 0, old_end, 0)
    fields = {}
    events = []
    next_allocation = heap + 0x300

    # Supply fixture timing, typed message fields and UI notification plumbing.
    # Keep the actual deck dispatch, loop setter, phase planner and preview flags.
    ui_helpers = {
        0x2A09C, 0x2A168, 0x29F7C, 0x341BC, 0x369D8, 0x3A136A, 0x3A1752, 0x3B2558,
        0x3B2974, 0x4BFA6, 0x32D2FA, 0x32D326, 0x5D045C, 0x5D047C,
        0xA5B3C, 0x17DC78, 0x182A30, 0x187FD0,
    }
    # Release checks stop at the backend request. A scheduled voice has yet to render.
    release_actions = {0x183100: "release loop", 0x180558: "release Flux"}

    def bridge(cpu, address, _size, _data):
        nonlocal next_allocation
        if clock_probe is not None and clock_probe.intercept(cpu, address):
            return
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        sp = cpu.reg_read(UC_ARM_REG_SP)
        if address in (0x512C4, 0x59652):
            cpu.reg_write(regs[address == 0x59652], root)
            return
        if address == 0x32D72E:
            cpu.reg_write(regs[0], get(r0)[0])
        elif address in (0x32DD32, 0x32D996):
            if address == 0x32D996:
                assert r1 == 0x27
            put(r2 if address == 0x32D996 else r1, slot if address == 0x32D996 else 1)
            cpu.reg_write(regs[0], 1)
        elif address in (0x32DBF6, 0x32DC90, 0x32DA30):
            value = fields.get(r1, 0) if r0 != message else 0
            if address == 0x32DBF6:
                cpu.mem_write(r2, bytes((value,)))
            elif address == 0x32DA30:
                put(r2, value)
            else:
                write_pair(r2, value)
            cpu.reg_write(regs[0], int(r0 != message and r1 in fields))
        elif address == 0x32D2D0:
            cpu.mem_write(r0, bytes(0xCC))
        elif address == 0x32D732:
            put(r0, r1)
            events.append(("message", r1))
        elif address in (0x32D5F4, 0x32D48A, 0x32DACA):
            fields[r1] = pair(r2, r3) if address == 0x32D5F4 else r2
        elif address in (0x176C00, 0x176368, 0x17AA80):
            coordinate = pair(r2, r3)
            value = round(coordinate * time_per_beat / beat) if address == 0x176368 else round(
                coordinate * beat / time_per_beat)
            write_pair(r0, value)
        elif address == 0x4CDD0:
            write_pair(r1, clock)
        elif address == 0x17F468:
            write_pair(r2, 10 * time_per_beat)
        elif address in (0x15C05E, 0x173830, 0x40A58, 0x43C5C):
            cpu.reg_write(regs[0], 0)
        elif address == 0x5D055C:
            cpu.reg_write(regs[0], unpack("<I", pack("<f", pair(r0, r1)))[0])
        elif address == 0x5D054C:
            low, high = unpack("<II", pack("<d", pair(r0, r1)))
            cpu.reg_write(regs[0], low)
            cpu.reg_write(regs[1], high)
        elif address in (0x5D050C, 0x5D04CC, 0x5D05CC):
            if address == 0x5D050C:
                value = int(unpack("<d", pack("<II", r0, r1))[0])
            else:
                number, divisor = pair(r0, r1), pair(r2, r3)
                quotient, remainder = divmod(abs(number), abs(divisor))
                value = remainder if address == 0x5D05CC else quotient
                if number < 0:
                    value = -value
            cpu.reg_write(regs[0], value & 0xFFFFFFFF)
            cpu.reg_write(regs[1], (value >> 32) & 0xFFFFFFFF)
        elif address == 0x5D01EC:
            cpu.reg_write(regs[0], next_allocation)
            next_allocation += 0x40
        elif address == 0x3B2AD0:
            if get(r0)[0] == 0x7D:
                events.append(("loop notification", pair(*get(r2, 2))))
        elif address == 0x20C160:
            put(r2, r2 + 8, 0)
            write_pair(r3, 10 * beat)
        elif address == 0x176450 and promotion is not None:
            # Supply a voice position for the clock snapshot. Leave the decision to take it in ARM.
            write_pair(r3, round(start * beat / time_per_beat))
        elif address in (0x174BC8, 0x17C662):
            cpu.reg_write(regs[0], 0x3F800000)
        elif address == 0x20C0BA:
            events.append(("set local clock", pair(*get(sp, 2))))
        elif address == 0x20C158:
            events.append(("clear local clock expiry",))
            return
        elif address == 0x184FD8:
            events.append(("loop request", pair(*get(sp, 2)), pair(*get(sp + 8, 2))))
            return
        elif address == 0x34DE0:
            events.append(("slice setup", get(sp + 8)[0]))
        elif address == 0x178BBC:
            events.append(("voice loop", pair(*get(sp, 2)), pair(*get(sp + 8, 2))))
        elif address == 0x179638:
            events.append(("preview loop", pair(r2, r3), pair(*get(sp, 2)), pair(*get(sp + 8, 2))))
        elif address == 0x1791E0:
            events.append(("preview", pair(r2, r3), pair(*get(sp, 2))))
        elif address == 0x17B980:
            events.append(("seek", pair(r1, r2)))
        elif address == 0x17FE44:
            events.append(("park preview", pair(*get(r1, 2))))
            return
        elif address in release_actions:
            events.append((release_actions[address],))
            if promotion is not None and address == 0x183100 and not arm.mem_read(deck + 0x15, 1)[0]:
                # Run the ordinary release helper when there is no parent loop to change.
                return
        elif address not in ui_helpers and address not in (0x179500, 0x17A688, 0x17A906, 0x18FE46):
            return
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hook = arm.hook_add(UC_HOOK_CODE, bridge)
    try:
        put(message, press)
        call(0x51290, root, message, 0, output)
        recalls_occupied_pad = press == 0xA4 and state not in (3, 4, 10, 11)
        assert get(controller + 0xD8)[0] == (slot if recalls_occupied_pad else 0xFFFFFFFF)
        state_at_release = get(controller + 8)[0]
        press_events = events[:]
        events.clear()
        if clock_probe is not None:
            return clock_probe.check(state_at_release, press_events)
        if promotion is not None:
            audible, has_local_clock = promotion
            assert state_at_release in (2, 6, 9)
            arm.mem_write(voice + 0x4C, bytes((audible,)))
            arm.mem_write(deck + 0xF1, bytes((has_local_clock,)))
            positions = tuple(get(deck + offset, 2) for offset in (0x3C, 0x44, 0xDC))
            call(0x4CED8, root, 1, 0, 0)
            assert tuple(arm.mem_read(deck + 0xC1, 3)) == (1, 0, 0)
            assert tuple(get(deck + offset, 2) for offset in (0x3C, 0x44, 0xDC)) == positions
            expected = ("clear local clock expiry",) if has_local_clock else (
                "set local clock", round(start * beat / time_per_beat))
            assert events == ([expected] if audible and state_at_release == 9 else []), (promotion, events)
            events.clear()
            put(message, release)
            call(0x51290, root, message, 0, output)
            assert tuple(arm.mem_read(deck + 0xC1, 3)) == (1, 0, 0)
            assert not any(event[0] == "park preview" for event in events), events
            if state_at_release == 2 and not active_loop:
                assert events == ([("release loop",)] if flux else []), events
                assert tuple(get(deck + offset, 2) for offset in (0x3C, 0x44, 0xDC)) == positions
            return {2: "ordinary Play handoff", 6: "loop state Play handoff", 9: "slicing state Play handoff"}[
                state_at_release]
        put(message, release)
        call(0x51290, root, message, 0, output)
    finally:
        arm.hook_del(hook)

    expected_loop = state in (6, 9)
    case = (state, playing, sync, flux, active_loop, quantum, slot, start, length, press, release)
    if playing:
        expected_press = [("seek", start)] if recalls_occupied_pad else []
        assert [event for event in press_events if event[0] != "set local clock"] == expected_press, (case, press_events)
        assert tuple(get(deck + offset, 2) for offset in (0x1C, 0x24)) == ((old_start, 0), (old_end, 0))
        assert state_at_release == state, (case, state_at_release)
        assert not events, (case, events)
        return "playing exact seek" if recalls_occupied_pad else "playing message leaves loop alone"

    assert ("message", 0xA3) in press_events and fields[0x19] == start, (case, press_events)
    expected_quantum = min(1, quantum / beat) if sync else 0
    assert unpack("<f", pack("<I", fields[0x1B]))[0] == expected_quantum
    assert (("loop request", start, start + length) in press_events) == expected_loop, (case, press_events)
    if expected_loop:
        # The fixed grid measures the installed span at the voice boundary.
        loop_start = pair(*get(deck + 0x1C, 2))
        loop_end = pair(*get(deck + 0x24, 2))
        assert loop_end - loop_start == span, (case, loop_start, loop_end)
        assert ("voice loop", loop_start, loop_end) in press_events, (case, press_events)
        assert ("preview loop", clock, loop_start, loop_end) in press_events, (case, press_events)
        short_loop = 0x7D7 <= span <= 0x7D7 + 0xF9C2
        assert (("slice setup", 8) in press_events) == short_loop, (case, press_events)
        assert state_at_release == (9 if short_loop else 6), (case, state_at_release)
        outcome = "stopped preview installs loop"
    else:
        assert ("loop notification", start) in press_events, (case, press_events)
        assert ("loop notification", start + length) in press_events, (case, press_events)
        assert ("voice loop", old_start, old_end) not in press_events, (case, press_events)
        preview = ("preview loop", clock, old_start, old_end) if active_loop else (
            "preview", clock, round(start * beat / time_per_beat))
        assert preview in press_events, (case, press_events)
        outcome = "stopped preview retains loop state"
    wanted = []
    if state_at_release != 9 or release != 0xA8:
        if not active_loop:
            wanted = [("park preview", start)]
        elif flux:
            wanted = [("release Flux",) if expected_loop else ("release loop",)]
    assert events == wanted, (case, events, wanted)
    return outcome


if __name__ == "__main__":
    counts = Counter(
        replay(*case)
        for case in product(
            (1, 2, 6, 9), (False, True), (False, True), (False, True), (False, True),
            (beat // 4, beat // 2, beat, 4 * beat), (0, 7),
            (20_000_059, 25_440_000), (5_000_000, 90_123_400), (0xA6, 0xA8),
        )
    )
    print(f"{counts.total()} stored-loop pad sequences passed.")
    for name, count in sorted(counts.items()):
        print(f"{count:4} {name}")
    handoffs = Counter(
        replay(6, False, sync, flux, False, beat, 0, 20_000_059, 5_000_000, 0xA6, promotion)
        for sync, flux, promotion in product((False, True), (False, True), product((False, True), repeat=2))
    )
    print(f"{handoffs.total()} stored-loop Play handoffs passed.")
    playing_routes = Counter(
        replay(state, True, sync, flux, active_loop, quantum, slot, 20_000_059, 5_000_000, release, press=press)
        for state, sync, flux, active_loop, quantum, slot, press, release in product(
            range(1, 13), (False, True), (False, True), (False, True), (beat // 4, beat // 2, beat, 4 * beat),
            (0, 7), (0xA4, 0xA5), (0xA6, 0xA7, 0xA8),
        )
    )
    print(f"{playing_routes.total()} playing pad routes passed across all 12 controller states.")
    for name, count in sorted(playing_routes.items()):
        print(f"{count:4} {name}")
