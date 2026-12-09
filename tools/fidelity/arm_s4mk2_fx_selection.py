"""Run S4 MK2 slot commands through TDJ1's effect selection handler."""

from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R8, UC_ARM_REG_SP

from arm_channel_filter import float_word
from arm_hotcue_launch import arm, get, put, regs, sentinel
from compare_key_lock import ArchiveStretch


SLOT_KNOBS = ((0x15721C, 0x1572B8, 0x157354), (0x1573F0, 0x15748C, 0x157528))
SLOT_BUTTONS = ((0x1581FA, 0x158278, 0x1582F6), (0x158374, 0x1583F2, 0x158470))
DEPTH_KNOBS = (0x156F9C, 0x15706E)


def replay(archive):
    allocate = archive.allocate
    engine, mapping = allocate(0x2000), allocate(0x600)
    views = (allocate(0x400), allocate(0x400))
    sink, values, action, vtable, field, message, context, dispatch, buttons = (
        allocate(0x200) for _ in range(9)
    )
    put(action + 4, mapping, sink)
    put(mapping + 0x10, sink)
    put(mapping + 0x24, values)
    put(mapping + 0x30, buttons)
    put(mapping + 0x80, sink)
    put(sink, vtable)
    put(sink + 0x10, sink)
    put(sink + 0x24, values)
    put(vtable + 0x18, dispatch | 1)
    cache = engine + 0xAAC
    packets = []

    def selected(side):
        return get(cache + side * 0x1B8 + 0x18)[0]

    def bridge(cpu, address, _size, _context):
        if address in (0x5C80C, 0x5CE6C):
            cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)
            return
        if address == 0x5CCF8:
            # There is no UI observer in this fixture.
            put(cpu.reg_read(UC_ARM_REG_SP) + 0x30, cpu.reg_read(UC_ARM_REG_R8))
            cpu.reg_write(UC_ARM_REG_PC, 0x5CD81)
            return
        if address == dispatch:
            pointer = cpu.reg_read(regs[1])
            packets.append(bytes(cpu.mem_read(pointer, 0xCC)))
        elif address == 0x15D5DA:
            for side in range(2):
                put(mapping + 0x90 + side * 0x1B8 + 0x18, selected(side))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hooks = [
        arm.hook_add(UC_HOOK_CODE, bridge, begin=address, end=address)
        for address in (0x5C80C, 0x5CE6C, 0x5CCF8, 0x641BA, 0x199520, dispatch, 0x15D5DA)
    ]

    def packet(callback, argument):
        packets.clear()
        put(field, argument)
        archive.call(callback, action, field)
        assert packets
        arm.mem_write(message, packets[-1])
        assert get(message)[0] == 0x55

    def read_field(getter, key):
        archive.call(getter, message, key, field)
        assert arm.reg_read(regs[0]) == 1
        return get(field)[0]

    cases = 0
    try:
        for index in range(28, 36):
            put(values + index * 4, float_word(0.25 + (index - 28) / 16))
        for side, old, slot, button in product(range(2), range(3), range(3), (False, True)):
            view = views[side]
            arm.mem_write(view, bytes(0x400))
            arm.mem_write(view + old * 0x40 + 0x34, b"\1")
            put(view + 0x14C, old)
            archive.call(0x148DE8, cache, side, old)
            archive.call(0x148DE8, cache, 1 - side, 1)
            callback = (SLOT_BUTTONS if button else SLOT_KNOBS)[side][slot]
            packet(callback, 1 if button else float_word(0.625))
            assert read_field(0x32D996, 0x4D) == slot
            archive.call(0x5C578, engine, view, message, context)
            assert (selected(side), selected(1 - side)) == (slot, 1)
            for target in (side, 1 - side):
                packet(DEPTH_KNOBS[target], float_word(0.875))
                assert read_field(0x32D996, 2) == target
                assert read_field(0x32D996, 0x4D) == selected(target)
                assert read_field(0x32DA30, 0x47) == float_word(0.875)
            cases += 1
        print(f"{cases} slot knob and button transitions passed through the native selection handler.")
    finally:
        for hook in hooks:
            arm.hook_del(hook)


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay(archive)
    finally:
        archive.accelerate.close()
