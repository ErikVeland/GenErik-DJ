"""Replay Play and pad release after a stopped ordinary Hotcue preview."""

from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, entries, get, message, put, regs, root, run, sentinel, stack, voice


def call(address, *args):
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
    for register, value in zip(regs, args):
        arm.reg_write(register, value)
    arm.emu_start(address | 1, sentinel, count=3000)
    assert arm.reg_read(UC_ARM_REG_PC) == sentinel


def positions():
    return tuple(get(deck + offset, 2) for offset in (0x3C, 0x44, 0xDC))


def verify(sync, flux, size, state, live_clock, offset, already_playing):
    start_clock = 23 * beat + 1
    target, source = run(17 * beat + offset, start_clock, size, sync, True, flux, size)
    controller = entries + 16
    slot = 3
    put(controller + 8, state)
    put(controller + 0xD8, slot)
    clock = target + 91 if already_playing else start_clock
    put(root + 0x804, clock, 0)
    put(root + 0x34, clock, 0)
    arm.mem_write(root + 0x800, bytes((live_clock,)))
    # Represent the audio voice just before its deadline or already running.
    arm.mem_write(voice + 0x4C, bytes((already_playing,)))
    before = positions()
    renderer_calls = []

    def bridge(cpu, address, _size, _data):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x43C5C:
            cpu.reg_write(regs[0], 0)
        elif address == 0x1737C8:
            # Use the same clock coordinate for the live and cached inputs.
            put(r0, r2, r3)
        elif address == 0x32D996:
            assert (r0, r1) == (message, 0x27)
            put(r2, slot)
        elif address in (0x181338, 0x180488, 0x1791E0, 0x17B980, 0x186454):
            raise AssertionError(f"Unexpected start, clock restore, or seek at {address:#x}")
        else:
            if address == 0x1818F8:
                assert r0 == deck and r3 == 0
                renderer_calls.append(address)
            return
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hook = arm.hook_add(UC_HOOK_CODE, bridge)
    try:
        call(0x4CED8, root, 1)
        assert renderer_calls == [0x1818F8]
        assert tuple(arm.mem_read(deck + 0xC1, 3)) == (1, 0, 0)
        assert positions() == before, (target, source, before, positions())
        call(0x373EC, controller, message, root + 0xA98)
        assert get(controller + 0xD8) == (0xFFFFFFFF,)
        assert tuple(arm.mem_read(deck + 0xC1, 3)) == (1, 0, 0)
        assert positions() == before, (target, source, before, positions())
    finally:
        arm.hook_del(hook)


if __name__ == "__main__":
    count = 0
    for args in product(
        (False, True), (False, True), (beat // 4, beat // 2, beat, 4 * beat),
        (1, 6), (False, True), (0, 512, 2300, 4095), (False, True),
    ):
        verify(*args)
        count += 1
    print(f"{count} stopped Hotcue handoff and release comparisons passed.")
