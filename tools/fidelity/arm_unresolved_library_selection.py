"""Replay the TDJ1 library handler when its selected row cannot be resolved."""

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import (
    UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R8, UC_ARM_REG_R10, UC_ARM_REG_R11, UC_ARM_REG_SP,
)

from arm_hotcue_launch import arm, deck, entries, get, put, regs, root, stack, voice
from arm_stored_loop_recall import controller


def run(mode):
    arm.mem_write(root, bytes(0xA000))
    lookup = root + 0x6D8
    put(root + 0x7F4, entries, entries + 4)
    put(entries, controller)
    put(controller, deck, 0, mode)
    put(deck + 0x3C, 1250000, 0)
    put(deck + 0x44, 1250000, 0)
    arm.mem_write(voice + 0x4C, b"\0")
    arm.mem_write(controller + 0x96, bytes((mode == 6,)))
    initial = bytes(arm.mem_read(controller, 0x18C))
    unloaded_catalog = root + 0x8000
    put(lookup + 0x5C, unloaded_catalog, unloaded_catalog)
    group_id, track_id, output = stack + 0x10, stack + 0x18, stack + 0x20
    put(group_id, 5)
    put(track_id, 42)
    put(output, 0, 0)
    for register, value in zip(regs, (lookup, group_id, track_id, output)):
        arm.reg_write(register, value)
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_R8, root + 0x8000)
    arm.reg_write(UC_ARM_REG_R10, root + 0x9000)
    arm.reg_write(UC_ARM_REG_R11, root)
    visited = set()

    def bridge(cpu, address, _size, _data):
        if address in (0x1C9910, 0x1C9A0E, 0x418F0, 0x4F424):
            visited.add(address)
        if address in (0x5D045C, 0x5D047C):
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hook = arm.hook_add(UC_HOOK_CODE, bridge)
    try:
        arm.emu_start(0x58896 | 1, 0x59638, count=1500)
        assert arm.reg_read(UC_ARM_REG_PC) == 0x59638
    finally:
        arm.hook_del(hook)
    assert visited == {0x1C9910, 0x1C9A0E}, visited
    assert bytes(arm.mem_read(controller, 0x18C)) == initial
    assert get(root + 0x7F4, 2) == (entries, entries + 4)
    assert get(entries) == (controller,)
    assert get(deck + 0x3C, 4) == (1250000, 0, 1250000, 0)
    assert arm.mem_read(voice + 0x4C, 1) == b"\0"
    print(f"Unresolved TDJ1 library selection kept controller state {mode} and the parked source.")


if __name__ == "__main__":
    for mode in (1, 6, 9):
        run(mode)
