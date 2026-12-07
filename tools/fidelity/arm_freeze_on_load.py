"""Replay TDJ1's post-load preference and ordinary Freeze controller entry."""

from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R8, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, get, put, regs, root, stack, voice
from arm_native_stored_loop import create_restored_cue
from arm_ordinary_freeze import OrdinaryFreeze
from arm_stored_loop_recall import controller, replay
from arm_superslicer_row_ownership import initialize_modes


def post_load_notice(enabled, deck_id):
    dispatch = 0x4800
    notices = []

    def bridge(cpu, address, _size, _data):
        r0, r1, r2 = (cpu.reg_read(reg) for reg in regs[:3])
        if address == 0x32D302:
            put(r0, r1, r2)
        elif address == dispatch:
            assert r0 == root
            notices.append(get(r1, 2))
        else:
            return
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    put(root, root + 0x3100)
    put(root + 0x3100, dispatch | 1)
    put(deck + 8, deck_id)
    arm.mem_write(root + 0x894, bytes((enabled,)))
    put(stack + 0x30, deck, root)
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_R8, root)
    hook = arm.hook_add(UC_HOOK_CODE, bridge)
    try:
        arm.emu_start(0x41CDA | 1, 0x41D14, count=200)
        assert arm.reg_read(UC_ARM_REG_PC) == 0x41D14
    finally:
        arm.hook_del(hook)
    return notices


class LoadedFreeze(OrdinaryFreeze):
    def __init__(self, mode):
        super().__init__(False, False, False, False, 0, 0, 0)
        self.mode = mode

    def intercept(self, cpu, address):
        starts_dispatch = address == 0x51290 and not self.begun
        handled = super().intercept(cpu, address)
        if starts_dispatch:
            self.held = get(controller + 0x78)[0]
            arm.mem_write(self.held, bytes((1,)) * 8)
            self.transport = self.transport_state()
        return handled

    @staticmethod
    def transport_state():
        return (
            get(deck + 0x1C, 4), get(deck + 0x3C, 4), get(deck + 0xDC, 2),
            arm.mem_read(deck + 0x14, 3), arm.mem_read(deck + 0xC1, 3),
            arm.mem_read(voice + 0x4C, 1),
        )

    def check(self, mode, events):
        entered_freeze = self.mode == 1
        assert mode == (6 if entered_freeze else self.mode)
        if entered_freeze:
            assert arm.mem_read(controller + 0x96, 1) == b"\1"
            assert arm.mem_read(self.held, 8) == bytes(8)
        assert self.transport_state() == self.transport
        assert not events and not self.preview_requests and not self.render_requests


if __name__ == "__main__":
    for enabled, deck_id in product((False, True), (1, 2)):
        notices = post_load_notice(enabled, deck_id)
        assert notices == ([(0xAF, deck_id)] if enabled else [])
    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    for mode in range(12):
        replay(mode, False, False, False, False, 0, 0, seek, length, 0xAA,
               restored_cue=record, clock_probe=LoadedFreeze(mode), press=0xAF)
    print("4 post-load preference and deck-ID cases passed.")
    print("12 controller modes checked. Only mode 1 enters ordinary Freeze, with transport unchanged.")
