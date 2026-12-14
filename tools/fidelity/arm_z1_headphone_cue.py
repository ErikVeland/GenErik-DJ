"""Replay original Z1 Cue presses through deck lookup and pre-fader listen."""
from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R4, UC_ARM_REG_SP

from arm_deck_pfl import DeckPFL
from arm_hotcue_launch import arm, get, put, regs, stack
from arm_s4mk2_cue_mix import divide_signed
from compare_key_lock import ArchiveStretch

CUE = (0x15B708, 0x15B78E)


def replay(archive):
    action, mapping, modifiers, sink, vtable, dispatch, field, message = (
        archive.allocate(0x100) for _ in range(8)
    )
    session = archive.allocate(0x1000)
    peer_mixer, track, peer_track = (archive.allocate(0x400) for _ in range(3))
    table, pointers = session + 0x840, session + 0x860
    put(0x798020, session + 0x900)
    put(action + 4, mapping)
    put(mapping + 0x30, modifiers)
    put(mapping + 0x80, sink)
    put(sink, vtable)
    put(vtable + 0x18, dispatch | 1)
    archive.imports[0x5D04CC] = divide_signed
    pfl = DeckPFL()
    pfl.router = session + 0x10
    commands = []

    def capture(cpu, _address, _size, _context):
        commands.append(bytes(cpu.mem_read(cpu.reg_read(regs[1]), 0xCC)))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def press(side, *, shifted=False, registered=True):
        commands.clear()
        put(modifiers, 2 if shifted else 0)
        put(field, 0)
        archive.call(CUE[side], action, field)
        assert not commands
        put(field, 1)
        archive.call(CUE[side], action, field)
        [packet] = commands
        arm.mem_write(message, packet)
        assert get(message)[0] == (0x17 if shifted else 0x1B)
        archive.call(0x32D996, message, 2, field)
        assert arm.reg_read(regs[0]) == 1 and get(field)[0] == side
        if not shifted:
            put(track + 8, side + 1)
            put(track + 0x4C, side)
            put(peer_track + 8, 2 - side)
            put(peer_track + 0x4C, 1 - side)
            put(pointers, peer_track, track)
            put(table, pointers, pointers + 4)
            put(session + 0x7F4, table, table + (8 if registered else 4))
            put(field, side + 1)
            arm.reg_write(regs[0], session)
            arm.reg_write(regs[1], field)
            arm.reg_write(UC_ARM_REG_SP, stack)
            # Stop before UI publication or at the no-match return.
            expected = 0x5DA76 if registered else 0x5DB50
            arm.emu_start(0x5D9AD, expected, count=500)
            assert arm.reg_read(UC_ARM_REG_PC) == expected

    seqs = ((None,), (None, None), (None, None, None), (False, None), (True, None),
            (None, True, None, None), (None, False), (True, None, True))
    hook = arm.hook_add(UC_HOOK_CODE, capture, begin=dispatch, end=dispatch)
    try:
        for side, initial, sequence, frames in product(range(2), (False, True), seqs, (64, 128, 256)):
            pfl.reset()
            archive.call(0x17D5AC, peer_mixer + 0x18)
            put(pfl.router + 0xA8 + side * 4, pfl.mixer)
            put(pfl.router + 0xA8 + (1 - side) * 4, peer_mixer)
            archive.call(0x16FDF4, pfl.router, 1 - side, 1)
            archive.call(0x16FDF4, pfl.router, side, int(initial))
            pfl.set_position(1, 1)
            pfl.render_buses(frames)
            control_master, _ = pfl.render_buses(frames)
            selected = initial
            press(side, shifted=True)
            press(side, registered=False)
            archive.call(0x16FE2A, pfl.router, side)
            assert arm.reg_read(regs[0]) == int(selected)
            for event in sequence:
                if event is None:
                    press(side)
                    selected = not selected
                else:
                    archive.call(0x16FDF4, pfl.router, side, int(event))
                    selected = event
                archive.call(0x16FE2A, pfl.router, side)
                assert arm.reg_read(regs[0]) == int(selected)
            pfl.render_buses(frames)
            master, cue = pfl.render_buses(frames)
            assert master == control_master
            level = int(get(pfl.mixer + 0x1C)[0] / 8 + 0.5)
            assert abs(level - (0.85 if selected else 0) * pfl.unity / 8) < 1
            assert cue == (level,) * frames
            archive.call(0x16FE2A, pfl.router, 1 - side)
            assert arm.reg_read(regs[0]) == 1
        print("96 archived Cue sequences and 96 unregistered-target controls passed.")
    finally:
        arm.hook_del(hook)


if __name__ == "__main__":
    ref = ArchiveStretch(b"")
    try:
        replay(ref)
    finally:
        ref.accelerate.close()
