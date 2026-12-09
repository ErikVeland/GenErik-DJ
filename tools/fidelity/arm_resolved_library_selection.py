"""Replay the archive's selection and existing-deck replacement decision."""
from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import (
    UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R4, UC_ARM_REG_R6,
    UC_ARM_REG_R8, UC_ARM_REG_R10, UC_ARM_REG_R11, UC_ARM_REG_SP,
)

from arm_hotcue_launch import arm, deck, entries, get, message, peer, put, regs, root, sentinel, stack, voice


def replay(target, same_track, deck_playing, start_requested, voice_active):
    arm.mem_write(root, bytes(0xA000))
    put(0x798020, root + 0x9000)
    put(root + 0x7F4, entries, entries + 8)
    put(entries, entries + 0x20, entries + 0x40)
    for index, current in enumerate((deck, peer)):
        put(entries + (index + 1) * 0x20, current)
        put(current, 0x7A2B70)
        put(current + 8, index + 101, index + 1)
        put(current + 0x30, current + 0x400, current + 0x404)
        put(current + 0x400, voice + index * 0x100)
        put(voice + index * 0x100 + 0x0C, index + 41, 1)
    selected = (deck, peer)[target]
    arm.mem_write(selected + 0xBC, bytes([deck_playing]))
    arm.mem_write(selected + 0xC1, bytes([start_requested, 0, deck_playing]))
    other = (peer, deck)[target]
    arm.mem_write(other + 0xBC, b"\x01")
    arm.mem_write(voice + target * 0x100 + 0x4C, bytes([voice_active]))
    other_voice = voice + (1 - target) * 0x100
    arm.mem_write(other_voice + 0x4C, b"\x01")
    put(other + 0x3C, 0x3880, 0, 21_250_000, 0)
    put(other_voice + 0x74, 0x7880, 0)
    peer_state = (bytes(arm.mem_read(other, 0x100)), bytes(arm.mem_read(other_voice, 0x100)))

    preparation = root + 0x8000
    incoming = preparation + 0x200
    vtable = preparation + 0x400
    browser = message
    unwind_state = stack + 0x400
    put(incoming, vtable)
    put(incoming + 0x10, -1, -1)
    put(vtable + 8, sentinel | 1)
    put(browser + 0x3E0, target + 41 if same_track else 97, 1)
    observed = []
    published = []

    def bridge(cpu, address, _size, _data):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x1C9910:
            # Supply a resolved browser row. Keep the dispatch and deck lookup.
            cpu.reg_write(regs[0], 1)
        elif address == 0x418F0:
            observed.append("load")
            assert (r0, r1) == (root, target + 1)
            assert (r2, r3) == get(browser + 0x3E0, 2)
            return
        elif address == 0x4F424:
            observed.append("replace")
            assert (r0, r1, r2) == (root, target + 101, 0)
            return
        elif address == 0x41D26:
            observed.append("reuse")
            cpu.emu_stop()
            return
        elif address == 0x1819A6:
            observed.append("stop")
            assert arm.mem_read(selected + 0xBC, 1) == b"\0"
            assert arm.mem_read(selected + 0xC1, 3) == b"\0" * 3
            cpu.emu_stop()
            return
        elif address == 0x17A906:
            # Observe delivery to the selected audio voice.
            assert r0 == voice + target * 0x100
            observed.append("voice-stop")
        elif address == 0x5D01EC:
            assert r0 == 0x18C
            cpu.reg_write(regs[0], preparation)
        elif address == 0x29570:
            # Supply a newly prepared engine object.
            assert r0 == preparation
            put(preparation, incoming)
        elif address == 0x17DC78:
            assert r0 == incoming
            assert get(incoming + 0x10)[0] == 1
            assert arm.mem_read(incoming + 0x14, 1) == b"\0"
            published.append(r0)
        elif address == 0x5D050C:
            cpu.reg_write(regs[0], 0)
            cpu.reg_write(regs[1], 0)
        elif address not in (sentinel, 0x186014, 0x4FC30, 0x4F9F8, 0x17F2B4, 0x17AB48, 0x5D045C):
            return
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hook = arm.hook_add(UC_HOOK_CODE, bridge)
    try:
        arm.reg_write(UC_ARM_REG_SP, stack)
        arm.reg_write(UC_ARM_REG_R8, browser)
        arm.reg_write(UC_ARM_REG_R11, root)
        arm.reg_write(UC_ARM_REG_R4, target + 1)
        arm.reg_write(UC_ARM_REG_R6, 0)
        arm.reg_write(UC_ARM_REG_R10, unwind_state)
        arm.emu_start(0x58897, 0x59638, count=3500)
    finally:
        arm.hook_del(hook)
    expected = ["load", "reuse"] if same_track else ["load", "replace", "voice-stop", "stop"]
    assert observed == expected, (
        target, same_track, deck_playing, start_requested, voice_active, observed
    )
    assert published == ([] if same_track else [incoming])
    assert peer_state == (bytes(arm.mem_read(other, 0x100)), bytes(arm.mem_read(other_voice, 0x100)))
    return "+".join(observed[1:])


if __name__ == "__main__":
    print("deck,same_track,playing,start_requested,voice_active,route")
    for case in product(range(2), (False, True), (False, True), (False, True), (False, True)):
        result = replay(*case)
        print(",".join([*(str(int(value)) for value in case), result]))
