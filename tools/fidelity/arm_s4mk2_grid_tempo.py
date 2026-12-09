"""Replay the archived GUI's S4 MK2 grid tempo commands."""

from itertools import product
from struct import pack, unpack

from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_R5

from arm_grid_tap_write import call, clear_message, ret
from arm_hotcue_launch import arm, get, put, regs, root, sentinel, stack


def float_word(value):
    return unpack("<I", pack("<f", value))[0]


def run(side, bpm, factor, light=0, busy=0):
    arm.ctl_flush_tb()
    ui, ui_table, sink, sink_table, field = (root + offset for offset in (0, 0x800, 0x900, 0xA00, 0xB00))
    deck_slot, submit_slot = sentinel + 4, sentinel + 8
    arm.mem_write(root, bytes(0x1000))
    arm.mem_write(stack, bytes(0x800))
    put(stack + 0x1C, ui)
    put(ui, ui_table)
    put(ui + 0xD0, sink)
    put(ui + 0x470, float_word(bpm))
    arm.mem_write(ui + 0x46C, bytes((light, busy)))
    put(ui_table + 0x54, deck_slot | 1)
    put(sink, sink_table)
    put(sink_table + 8, submit_slot | 1)
    arm.reg_write(UC_ARM_REG_R5, root + 0xC00)
    dispatched = []

    def bridge(cpu, address, _size, _data):
        r0, r1, r2 = (cpu.reg_read(reg) for reg in regs[:3])
        if address == 0x3B2C38:
            put(r2, float_word(factor))
        elif address == deck_slot:
            assert r0 == ui
            cpu.reg_write(regs[0], side)
        elif address == submit_slot:
            assert r0 == sink
            dispatched.append((r1, get(r1)[0]))
        elif address == 0xF0C72:
            cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)
            return
        ret(cpu)

    patched = (0x3A136A, 0x3A1752, 0x3B2C38, deck_slot, submit_slot, 0xF0C72)
    call(0xEF776, patches={**dict.fromkeys(patched, bridge), 0x5D0F9C: clear_message})

    scaled_word = float_word(unpack("<f", pack("<f", bpm))[0] * factor)
    scaled = unpack("<f", pack("<I", scaled_word))[0]
    expected = [0x38] if factor == -1 else [0x36] if 40 < scaled < 250 else []
    assert [command for _, command in dispatched] == expected, (bpm, factor, dispatched)
    for message, command in dispatched:
        call(0x32D996, message, 1, field)
        assert get(field)[0] == side
        if command == 0x36:
            call(0x32DA30, message, 0xA, field)
            assert get(field)[0] == scaled_word
    expected_flags = (light if busy else 1 - light, 1) if factor == -1 else (1, 0)
    assert tuple(arm.mem_read(ui + 0x46C, 2)) == expected_flags
    return [bytes(arm.mem_read(address, 0xCC)) for address, _ in dispatched]


if __name__ == "__main__":
    for side in (0, 1):
        for bpm, factor in [(70, 0.5), (80, 0.5), (80.00001, 0.5), (120, 0.5),
                            (125, 2), (124.99999, 2), (130, 2), (120, 2)]:
            run(side, bpm, factor)
        for light, busy in product((0, 1), repeat=2):
            run(side, 120, -1, light, busy)
    print("16 BPM scaling and 8 reset dispatch cases passed across both decks.")
