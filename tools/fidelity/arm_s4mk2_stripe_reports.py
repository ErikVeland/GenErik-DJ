"""Replay the TDJ1 S4 MK2 report reader and stripe wheel message order."""

from itertools import product
from struct import pack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, get, put, regs
from arm_scratch_release_cache import double_words, increment
from compare_key_lock import ArchiveStretch


def replay(archive):
    accessory, listener, vtable, bits, wheel_state, packet, field, queue = (
        archive.allocate(size) for size in (0x200, 0x80, 0x40, 12, 8, 98, 4, 256 * 0xCC)
    )
    provider = get(0x798124)[0]
    put(listener, vtable)
    put(accessory + 0x38, listener)
    put(accessory + 0x44, bits, 66)
    put(accessory + 0x74, wheel_state, wheel_state + 8)
    put(vtable + 0x18, 0x154943)
    digital, idle_sink, idle_vtable, idle_callback = (archive.allocate(size) for size in (4, 4, 0x20, 4))
    put(vtable + 8, digital | 1)
    put(idle_sink, idle_vtable)
    put(idle_vtable + 0x18, idle_callback | 1)
    play_order = []
    wall_ms = 0

    def bridge(cpu, address, _size, _context):
        if address == digital:
            bit = cpu.reg_read(regs[1])
            if bit in (24, 32) and cpu.reg_read(regs[2]):
                play_order.append(get(provider + 0x10)[0])
            if bit in (64, 65):
                side = bit - 64
                shifted = get(bits + (4 if side == 0 else 0))[0] >> (3 if side == 0 else 27) & 1
                cpu.reg_write(regs[0], provider)
                cpu.reg_write(regs[1], side)
                cpu.reg_write(regs[3], shifted)
                cpu.reg_write(UC_ARM_REG_PC, 0x148021)
                return
        elif address == 0x331898:
            for reg, word in zip(regs[:2], double_words(wall_ms)):
                cpu.reg_write(reg, word)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hooks = [
        arm.hook_add(UC_HOOK_CODE, bridge, begin=address, end=address)
        for address in (digital, idle_callback, 0x331898)
    ]
    archive.imports.update({0x5D01DC: archive.allocate, 0x5D03DC: increment})

    def reset():
        nonlocal wall_ms
        wall_ms = 0
        arm.mem_write(provider, bytes(0xDC))
        put(provider + 8, queue, 0, 0)
        put(provider + 0xB8, 0xC751F177, 0x3EE7C6F8, 0xC3ECE2A5, 0x3EE5D867)
        put(provider + 0xD8, idle_sink)
        put(bits, 0, 0, 0)
        put(wheel_state, -999, -999)
        put(field, 5)
        for offset in (0xA0, 0xAC):
            archive.call(0x331254, provider + offset, field)

    def send(side, position, time, held=False, shifted=False, play=False, alternate=False):
        raw = bytearray(98)
        raw[side * 4:side * 4 + 4] = pack("<I", position | time << 10)
        raw[16] = int(held) << side
        raw[12 - side] = (int(shifted) << 3) | int(play)
        raw[19] = int(alternate) << 7
        first = get(provider + 0x10)[0]
        arm.mem_write(packet, bytes(raw))
        archive.call(0x169D68, accessory, 1, packet, len(raw))
        assert arm.reg_read(regs[0]) == 1
        packets = []
        for index in range(first, get(provider + 0x10)[0]):
            message = queue + index * 0xCC
            kind = get(message)[0]
            archive.call(0x32D996, message, 2, field)
            assert arm.reg_read(regs[0]) == 1 and get(field)[0] == side
            if kind == 0xB1:
                archive.call(0x32D996, message, 0xD, field)
                ticks = get(field)[0]
                assert arm.reg_read(regs[0]) == 1
                archive.call(0x32DBF6, message, 0x3A, field)
                assert arm.reg_read(regs[0]) == 1
                packets.append((kind, ticks if ticks < 2**31 else ticks - 2**32, get(field)[0] & 0xFF))
            else:
                packets.append((kind,))
        return packets

    try:
        counter_cases = (
            (1023, 0, 1), (0, 1023, -1), (10, 522, 512), (522, 10, -512),
            (10, 523, -511), (523, 10, 511), (93, 93, 0),
        )
        for side, (start, end, ticks), time_wrap in product((0, 1), counter_cases, (False, True)):
            reset()
            assert send(side, start, (1 << 22) - 500 if time_wrap else 0) == []
            expected = [(0xB1, ticks, 0)] if ticks else []
            assert send(side, end, 1000) == expected
        for side in (0, 1):
            reset()
            assert send(side, 1022, 0) == []
            assert send(side, 1023, 1000, held=True, shifted=True) == [(0xB1, 1, 0), (0xB0,)]
            assert send(side, 0, 2000, held=True, shifted=True) == [(0xB1, 1, 1)]
            assert send(side, 1, 3000) == [(0xB1, 1, 1), (0xB2,), (0x26,)]
            before = get(provider + 0x10)[0]
            assert send(side, 2, 4000, play=True) == [(0xB1, 1, 0)]
            assert play_order.pop() == before + 1

        for side, direction, alternate, idle in product((0, 1), (-1, 1), (False, True), (0, 29, 30)):
            reset()
            def move(position, time, held=False):
                return send(side, (400 + direction * position) & 1023, time, held=held, alternate=alternate)

            assert move(0, 0, held=True) == [(0xB0,)]
            for turn in range(1, 6):
                assert move(40 * turn, 100 * turn, held=True) == [(0xB1, direction * 40, 1)]
            assert move(200, 500) == [(0xB2,)]
            wall_ms = idle
            before = get(provider + 0x10)[0]
            archive.call(0x1483F8, provider, 0)
            if idle == 30:
                assert get(provider + 0x10)[0] == before + 1
                assert get(queue + before * 0xCC)[0] == 0x26
                assert move(201, 1500) == [(0xB1, direction, 0)]
                continue
            assert get(provider + 0x10)[0] == before
            for turn in range(1, 5):
                assert move(200 + turn, 500 + 1000 * turn) == [(0xB1, direction, 0)]
            assert move(205, 5500) == [(0x26,)]
            assert move(206, 6500) == [(0xB1, direction, 0)]
    finally:
        for hook in hooks:
            arm.hook_del(hook)
    print("28 raw wheel-counter cases and 10 contact and motion reports passed.")
    print("24 coast sequences passed across both sides, directions, clock rates and idle boundaries.")


if __name__ == "__main__":
    archive = ArchiveStretch([])
    try:
        replay(archive)
    finally:
        archive.accelerate.close()
