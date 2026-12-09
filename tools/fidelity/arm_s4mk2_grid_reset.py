"""Replay the shifted third grid pad through the archived engine."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_grid_tap_write import call, clear_message, conversions, ret, words
from arm_hotcue_launch import arm, deck, entries, get, message, pair, peer, put, regs, root, sentinel
from arm_s4mk2_grid_tempo import float_word


def replay(side, manual_bpm, manual_origin):
    arm.ctl_flush_tb()
    deck_id = side + 1
    detected_bpm, detected_origin = 120, 8820
    arm.mem_write(root, bytes(0x8000))
    put(root + 0x7F4, entries, entries + 8)
    put(entries, entries + 8, entries + 12)
    put(entries + 8, deck, peer)
    put(deck, 0x7A2B70, 0, 1, 0)
    put(peer, 0x7A2B70, 0, 2, 1)
    call(0x32D302, message, 0x38, deck_id, patches={0x5D0F9C: clear_message})
    events = []

    def bridge(cpu, address, _size, _data):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x512C4:
            cpu.reg_write(regs[0], root)
            return
        if address == 0x181A1C:
            assert r1 == (deck, peer)[side]
            put(r0, 3 + side, 5)
        elif address == 0x1CA1C0:
            assert (r1, r2) == (3 + side, 5)
            put(r3 + 8, float_word(detected_bpm), float_word(manual_bpm), *words(detected_origin), *words(manual_origin))
            cpu.reg_write(regs[0], 1)
        elif address == 0x1C5F16:
            assert r0 == root + 0x6D8 and r2 == 1
            events.append(("record", get(r1 + 0x10, 2), pair(*get(r1 + 0x18, 2))))
        elif address == 0x5BE8C:
            flags = get(cpu.reg_read(UC_ARM_REG_SP))[0]
            assert r0 == root and r1 == deck_id and r3 == 0x7FFFFFFF and flags == 0
            events.append(("tempo", r2))
        elif address == 0x5B030:
            restore_detected = get(cpu.reg_read(UC_ARM_REG_SP))[0]
            assert (r0, r1, r2, r3, restore_detected) == (root, deck_id, 0, 0, 1)
            events.append(("origin",))
        elif address == 0x1C9A6C:
            cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)
            return
        ret(cpu)

    hooks = (0x512C4, 0x5D045C, 0x181A1C, 0x1CA1C0, 0x1C5F16, 0x5BE8C, 0x5B030, 0x1C9A6C)
    call(0x51290, root, message, patches={**dict.fromkeys(hooks, bridge), **conversions})
    expected = [("record", words(detected_origin), -1)]
    if manual_bpm not in (0, detected_bpm):
        expected.append(("tempo", float_word(detected_bpm)))
    if manual_origin not in (-1, detected_origin):
        expected.append(("origin",))
    assert events == expected, (events, expected)


if __name__ == "__main__":
    for case in product((0, 1), (0, 120, 144), (-1, 8820, 9800)):
        replay(*case)
    print("18 reset presses cleared the manual origin and restored detected tempo and phase when edited.")
