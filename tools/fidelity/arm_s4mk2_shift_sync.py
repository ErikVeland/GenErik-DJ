"""Replay the TDJ1 S4 MK2 Sync and Shift edge order."""

from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, get, put, regs
from arm_scratch_release_cache import double_words, increment
from compare_key_lock import ArchiveStretch


def replay(archive):
    archive.imports[0x5D03DC] = increment
    allocate = archive.allocate
    accessory, listener, bindings = (allocate(size) for size in (0x600, 0x900, 0x800))
    transport, raw_bits, listener_bits, vtable, output = (allocate(0x80) for _ in range(5))
    receive, ignore, packet, field = (allocate(size) for size in (4, 4, 0xCC, 4))
    queue = allocate(256 * 0xCC)
    provider = get(0x798124)[0]
    saved_provider = bytes(arm.mem_read(provider, 0xDC))
    put(accessory + 0x38, listener)
    put(accessory + 0x44, raw_bits, 85)
    put(listener, vtable)
    put(listener + 0x58, listener_bits)
    put(listener + 0x70, bindings)
    put(listener + 0xA8, output)
    put(output, vtable)
    put(vtable + 8, 0x151F2D)
    put(vtable + 0x18, receive | 1)
    ignored, ignore_type = allocate(8), allocate(0x20)
    put(ignored, ignore_type)
    put(ignore_type + 0x18, ignore | 1)
    for bit, binding_type, callback in ((34, 0x7A0FC4, 0x157705), (26, 0x7A1004, 0x157773)):
        binding = allocate(0x20)
        assert get(binding_type + 0x18)[0] == callback
        put(binding, binding_type, listener + 0x28)
        put(bindings + bit * 24 + 0x10, binding)
        put(bindings + (bit + 1) * 24 + 0x10, ignored)
    packets = []

    def trace(cpu, address, _size, _unused):
        if address == 0x2A4D8:
            cpu.reg_write(UC_ARM_REG_PC, 0x2A5C9)
            return
        if address == receive:
            packets.append(bytes(cpu.mem_read(cpu.reg_read(regs[1]), 0xCC)))
        elif address == 0x3A4F70:
            for register, word in zip(regs, double_words(5)):
                cpu.reg_write(register, word)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    for address in (receive, ignore, 0x3A4F70, 0x2A4D8):
        arm.hook_add(UC_HOOK_CODE, trace, begin=address, end=address)

    controller, deck, clock, context, reply = (allocate(size) for size in (0x200, 0x400, 0x80, 12, 0xCC))
    put(controller, deck)
    put(deck, 0x7A2B70, clock, 100)
    put(context, clock, 0, 0)
    arm.mem_write(controller + 0xBD, bytes((1,)))

    def send(side, bits):
        arm.mem_write(transport + 4 - side, bytes((bits,)))
        archive.call(0x16BC64, accessory, transport)

    try:
        for side, previous, current in product((0, 1), repeat=3):
            arm.mem_write(provider, bytes(0xDC))
            put(provider + 8, queue, 0, 0)
            send(side, previous << 3)
            send(side, (current << 3) | 4)
            if previous:
                assert len(packets) == 1 and get(provider + 0x10)[0] == 0
                arm.mem_write(packet, packets.pop())
                assert get(packet)[0] == 0x9E
            else:
                assert not packets and get(provider + 0x10)[0] == 1
                arm.mem_write(packet, bytes(arm.mem_read(queue, 0xCC)))
                assert get(packet)[0] == 0x23
            archive.call(0x32D996, packet, 2, field)
            assert arm.reg_read(regs[0]) == 1 and get(field)[0] == side
            put(controller + 8, 5, 1)
            archive.call(0x32D2D0, reply)
            archive.call(0x2A710, controller, packet, context, reply)
            assert get(controller + 8)[0] == (10 if previous else 5)
            if previous:
                assert get(reply)[0] == 0x45
            queued = get(provider + 0x10)[0]
            send(side, (current << 3) | 4)
            send(side, current << 3)
            send(side, 0)
            assert not packets and get(provider + 0x10)[0] == queued
    finally:
        arm.mem_write(provider, saved_provider)
    print("8 hardware edge sequences and 8 stripe dispatcher checks passed.")


if __name__ == "__main__":
    replay(ArchiveStretch([]))
