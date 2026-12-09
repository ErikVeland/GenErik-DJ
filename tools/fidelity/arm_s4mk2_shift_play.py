"""Replay the TDJ1 S4 MK2 Play button and the Key Lock command it emits."""

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R10, UC_ARM_REG_R11, UC_ARM_REG_SP

from arm_hotcue_launch import arm, get, put, regs, stack
from compare_key_lock import ArchiveStretch


def replay(archive):
    allocate = archive.allocate
    accessory, listener, transport = allocate(0x600), allocate(0x600), allocate(0x100)
    accessory_bits, mapping_bits, buttons, output, vtable = (allocate(0x80) for _ in range(5))
    bindings, engine, context = allocate(0x800), allocate(0x1000), allocate(0x200)
    no_action, collect_message, message, field = allocate(4), allocate(4), allocate(0xCC), allocate(4)

    put(accessory + 0x38, listener)
    put(accessory + 0x44, accessory_bits, 85)
    put(listener, vtable)
    put(listener + 0x58, mapping_bits)
    put(listener + 0x70, bindings)
    put(listener + 0x28 + 0x80, output)
    put(vtable + 8, 0x151F2D)
    put(output, vtable)
    put(vtable + 0x18, collect_message | 1)
    null_binding, null_vtable = allocate(0x20), allocate(0x20)
    put(null_binding, null_vtable)
    put(null_vtable + 0x18, no_action | 1)

    # The registration code at 0x153944 and 0x153976 binds these callable types.
    for play_bit, binding_type, callback in ((32, 0x7A1044, 0x1577E1), (24, 0x7A1084, 0x157867)):
        binding = allocate(0x20)
        assert get(binding_type + 0x18)[0] == callback
        put(binding, binding_type, listener + 0x28)
        put(bindings + play_bit * 24 + 0x10, binding)
        put(bindings + (play_bit + 3) * 24 + 0x10, null_binding)

    packets = []

    def collect(cpu, address, _size, _context):
        if address == collect_message:
            packets.append(bytes(cpu.mem_read(cpu.reg_read(regs[1]), 0xCC)))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hooks = [
        arm.hook_add(UC_HOOK_CODE, collect, begin=address, end=address)
        for address in (no_action, collect_message)
    ]

    # Supply two engine decks and enable the archived Key Lock operation.
    entries, left_entry, right_entry, left, right, capability = (allocate(0x180) for _ in range(6))
    put(engine + 0x7F4, entries, entries + 8)
    put(engine + 0x7CC, allocate(0x20))
    put(entries, left_entry, right_entry)
    put(left_entry, left)
    put(right_entry, right)
    put(left + 8, 100)
    put(right + 8, 200)
    put(capability, 3)
    put(0x798098, capability)

    def verify_key_lock(side):
        deck, peer = (left, right) if side == 0 else (right, left)
        put(context + 0xDC, 100 if side == 0 else 200)
        for initial in (0, 1):
            arm.mem_write(deck + 0x18, bytes([initial]))
            arm.mem_write(peer + 0x18, bytes([initial]))
            put(stack + 0x30, message)
            arm.reg_write(regs[0], 0x84 - 1)
            arm.reg_write(UC_ARM_REG_SP, stack)
            arm.reg_write(UC_ARM_REG_R10, context)
            arm.reg_write(UC_ARM_REG_R11, engine)
            arm.emu_start(0x513BF, 0x56EBC, count=1000)
            assert arm.reg_read(UC_ARM_REG_PC) == 0x56EBC
            assert arm.mem_read(deck + 0x18, 1)[0] == 1 - initial
            assert arm.mem_read(peer + 0x18, 1)[0] == initial

    def step(side, own, peer, expected=None):
        arm.mem_write(transport + 4 - side, bytes([own]))
        arm.mem_write(transport + 3 + side, bytes([peer]))
        archive.call(0x16BC64, accessory, transport)
        if expected is None:
            assert not packets
            return
        assert len(packets) == 1
        arm.mem_write(message, packets.pop())
        assert get(message)[0] == expected
        archive.call(0x32D996, message, 2, field)
        assert arm.reg_read(regs[0]) == 1 and get(field)[0] == side
        if expected == 0x84:
            archive.call(0x32DBF6, message, 0x13, field)
            assert arm.reg_read(regs[0]) == 1 and get(field)[0] & 0xFF == 1
            verify_key_lock(side)

    try:
        for side in (0, 1):
            step(side, 1, 8, 0x17)
            step(side, 1, 0)
            step(side, 0, 0)
            step(side, 8, 0)
            step(side, 9, 0, 0x84)
            step(side, 9, 0)
            step(side, 0, 0)
            step(side, 9, 0, 0x17)
            step(side, 8, 0)
            step(side, 1, 0, 0x84)
            step(side, 0, 0)
    finally:
        for hook in hooks:
            arm.hook_del(hook)
    print("22 hardware reports and 8 engine Key Lock toggles passed.")


if __name__ == "__main__":
    replay(ArchiveStretch([]))
