"""Replay the TDJ1 S4 MK2 Sync, Shift and platter order."""

from itertools import product
from struct import pack
from sys import argv

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, get, put, regs
from arm_scratch_release_cache import double_words, increment
from compare_key_lock import ArchiveStretch


def replay(archive, grid_gestures=False, wheel_order=False, grid_pads=False):
    archive.imports[0x5D03DC] = increment
    archive.imports[0x5D01EC] = archive.allocate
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
    clock_time = 5
    feedback_side, feedback_value = 0, 0
    written_feedback = []
    wheel_routes = []

    def trace(cpu, address, _size, _unused):
        if address == 0x2A4D8:
            cpu.reg_write(UC_ARM_REG_PC, 0x2A5C9)
            return
        if address == receive:
            message = bytes(cpu.mem_read(cpu.reg_read(regs[1]), 0xCC))
            if wheel_order:
                index = get(provider + 0x10)[0]
                cpu.mem_write(queue + index * 0xCC, message)
                put(provider + 0x10, index + 1)
            else:
                packets.append(message)
        elif address in (0x2E542, 0x332BC):
            wheel_routes.append(address)
            # Stop after mode dispatch. The deck fixture has no playable voice.
            cpu.reg_write(UC_ARM_REG_PC, 0x2EA8D if address == 0x2E542 else 0x336B7)
            return
        elif address in (0x3A4F70, 0x331898):
            for register, word in zip(regs, double_words(clock_time if address == 0x3A4F70 else clock_time * 1000)):
                cpu.reg_write(register, word)
        elif address == 0x3B2D28:
            caller = cpu.reg_read(UC_ARM_REG_LR)
            assert caller in (0x149259, 0x149285)
            put(cpu.reg_read(regs[2]), feedback_side if caller == 0x149259 else feedback_value)
        elif address == 0x3B26B0 and get(cpu.reg_read(regs[0]))[0] == 0xD3:
            written_feedback.append(get(cpu.reg_read(regs[2]))[0])
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    for address in (receive, ignore, 0x3A4F70, 0x2A4D8, 0x3A136A, 0x3A1752, 0x3B26B0, 0x3B2D28):
        arm.hook_add(UC_HOOK_CODE, trace, begin=address, end=address)

    controller, deck, clock, context, reply = (allocate(size) for size in (0x200, 0x400, 0x80, 12, 0xCC))
    put(controller, deck)
    put(deck, 0x7A2B70, clock, 100)
    put(context, clock, 0, 0)
    arm.mem_write(controller + 0xBD, bytes((1,)))

    def send(side, bits):
        arm.mem_write(transport + 4 - side, bytes((bits,)))
        archive.call(0x16BC64, accessory, transport)

    def dispatch_grid_message(side):
        assert len(packets) == 1
        arm.mem_write(packet, packets.pop())
        assert get(packet)[0] == 0x9E
        archive.call(0x32D996, packet, 2, field)
        assert arm.reg_read(regs[0]) == 1 and get(field)[0] == side
        archive.call(0x32D2D0, reply)
        archive.call(0x2A710, controller, packet, context, reply)

    def verify_grid_gestures():
        nonlocal clock_time, feedback_side, feedback_value
        notifications = allocate(0x20)
        cursor = 27_500_000
        for side, close_with_shift, duration in product((0, 1), (0, 1), (0.1, 0.4, 0.400001, 0.8)):
            feedback = listener + 0x28 + 0x90 + side * 0x1B8 + 0x159
            arm.mem_write(feedback, bytes(1))
            written_feedback.clear()
            clock_time = 0
            put(controller + 8, 5, 1)
            put(controller + 0x14, notifications, notifications, notifications + 0x20)
            put(controller + 0x2C, cursor, 0)
            send(side, 8)
            send(side, 12)
            dispatch_grid_message(side)
            assert get(controller + 8, 2) == (10, 5) and get(reply)[0] == 0x45
            feedback_side, feedback_value = side, 1
            archive.call(0x32D2E2, packet, 0xD3)
            archive.call(0x148F1C, listener + 0x28 + 0x90, packet)
            assert arm.mem_read(feedback, 1)[0] == 1
            if not close_with_shift:
                send(side, 4)
                assert not packets
            clock_time = duration
            send(side, close_with_shift << 3)
            if duration <= 0.4:
                assert not packets and get(controller + 8)[0] == 10
                send(side, (close_with_shift << 3) | 4)
            dispatch_grid_message(side)
            assert get(controller + 8)[0] == 5 and get(controller + 0x2C)[0] == cursor
            emitted = get(notifications, (get(controller + 0x18)[0] - notifications) // 4)
            ended = next(notification for notification in emitted if get(notification)[0] == 0xD3)
            assert len(written_feedback) == 2 and written_feedback[-1] == 0
            feedback_value = 0
            archive.call(0x148F1C, listener + 0x28 + 0x90, ended)
            assert arm.mem_read(feedback, 1)[0] == 0
            send(side, 0)
            assert not packets
        print("16 active grid gestures passed, including the 400 ms boundary and stripe restore.")

    def verify_grid_pads():
        archive.imports[0x5D01CC] = archive.runtime_noop
        for side, ordinal, locked, shifted in product((0, 1), range(4), (0, 1), (0, 1)):
            binding = allocate(8)
            binding_type = (0x7A10C4 if side == 0 else 0x7A12C4) + ordinal * 0x40
            put(binding, binding_type, listener + 0x28)
            bit = (39 if side == 0 else 31) - ordinal
            put(bindings + bit * 24 + 0x10, binding)
            put(controller + 8, 10, 5)
            put(controller + 0x48, 106666, 0)
            arm.mem_write(controller + 0xBD, bytes((locked,)))
            base = shifted << 3
            mask = 0x80 >> ordinal
            send(side, base)
            for down, kind in ((True, 0xA9), (False, 0xAA)):
                send(side, base | mask if down else base)
                assert len(packets) == 1, (side, ordinal, down)
                arm.mem_write(packet, packets.pop())
                assert get(packet)[0] == kind
                archive.call(0x32D996, packet, 2, field)
                assert arm.reg_read(regs[0]) == 1 and get(field)[0] == side
                archive.call(0x32D996, packet, 0x27, field)
                assert arm.reg_read(regs[0]) == 1 and get(field)[0] == ordinal
                archive.call(0x32DBF6, packet, 0x39, field)
                assert arm.reg_read(regs[0]) == 1 and get(field)[0] & 0xFF == shifted
                archive.call(0x32D2D0, reply)
                archive.call(0x2A710, controller, packet, context, reply)
                assert get(controller + 0x48, 2) == (106666, 0)
                reply_kind = 0 if not down else ((0x3D if ordinal == 3 else 0x3E) if shifted and (not locked or ordinal == 3)
                                                  else 0x37 if not shifted and not locked else 0)
                assert get(reply)[0] == reply_kind, (side, ordinal, locked, shifted, get(reply)[0])
                if reply_kind == 0x37:
                    archive.call(0x32D996, reply, 0x58, field)
                    assert arm.reg_read(regs[0]) == 1 and get(field)[0] == ordinal
                    archive.call(0x32DC90, reply, 0x1A, field)
                    assert arm.reg_read(regs[0]) == 0
                elif reply_kind == 0x3E:
                    archive.call(0x32DA30, reply, 0x57, field)
                    assert arm.reg_read(regs[0]) == 1
                    assert bytes(arm.mem_read(field, 4)) == pack("<f", (0.5, 2.0, -1.0)[ordinal])
            send(side, 0)
            if not locked and not shifted:
                send(side, 8 | mask)
                assert len(packets) == 1
                arm.mem_write(packet, packets.pop())
                archive.call(0x32DBF6, packet, 0x39, field)
                assert arm.reg_read(regs[0]) == 1 and get(field)[0] & 0xFF == 1
                send(side, 0)
                assert len(packets) == 1
                packets.clear()
            put(bindings + bit * 24 + 0x10, 0)
        print("64 S4 pad edges passed for numbered writes, Shift, lock and retained platter phase.")
        print("8 same-report pad and Shift presses sampled the new Shift state.")

    def verify_wheel_order():
        nonlocal clock_time, feedback_side, feedback_value
        archive.imports[0x5D01DC] = archive.allocate
        wheel_state, raw, notifications = allocate(8), allocate(98), allocate(0x20)
        put(accessory + 0x74, wheel_state, wheel_state + 8)
        output_type = allocate(0x20)
        put(output, output_type)
        put(output_type + 0x18, receive | 1)
        put(vtable + 0x18, 0x154943)
        for address in (0x331898, 0x2E542, 0x332BC):
            arm.hook_add(UC_HOOK_CODE, trace, begin=address, end=address)

        for side, direction, release_exit in product((0, 1), (-1, 1), (False, True)):
            feedback = listener + 0x28 + 0x90 + side * 0x1B8 + 0x159
            arm.mem_write(feedback, bytes(1))
            arm.mem_write(provider, bytes(0xDC))
            put(provider + 8, queue, 0, 0)
            put(provider + 0xB8, 0xC751F177, 0x3EE7C6F8, 0xC3ECE2A5, 0x3EE5D867)
            put(provider + 0xD8, ignored)
            put(raw_bits, 0, 0, 0)
            put(listener_bits, 0, 0, 0)
            put(wheel_state, -999, -999)
            put(field, 5)
            for offset in (0xA0, 0xAC):
                archive.call(0x331254, provider + offset, field)
            put(controller + 8, 5, 1)
            put(controller + 0x14, notifications, notifications, notifications + 0x20)
            put(controller + 0x2C, 27_500_000, 0)
            clock_time = 0

            def report(step, buttons, expected_packets, expected_routes):
                payload = bytearray(98)
                payload[side * 4:side * 4 + 4] = pack("<I", (400 + direction * step) | (step * 1000) << 10)
                payload[12 - side] = buttons
                first = get(provider + 0x10)[0]
                arm.mem_write(raw, bytes(payload))
                archive.call(0x169D68, accessory, 1, raw, len(payload))
                assert arm.reg_read(regs[0]) == 1
                messages = [queue + index * 0xCC for index in range(first, get(provider + 0x10)[0])]
                assert [get(message)[0] for message in messages] == expected_packets, (side, step, buttons)
                wheel_routes.clear()
                for message in messages:
                    archive.call(0x32D996, message, 2, field)
                    assert arm.reg_read(regs[0]) == 1 and get(field)[0] == side
                    if get(message)[0] == 0xB1:
                        archive.call(0x32D996, message, 0xD, field)
                        assert arm.reg_read(regs[0]) == 1 and get(field)[0] == direction & 0xFFFFFFFF
                    archive.call(0x32D2D0, reply)
                    archive.call(0x2A710, controller, message, context, reply)
                assert wheel_routes == expected_routes, (side, step, wheel_routes)

            report(0, 8, [], [])
            report(1, 12, [0xB1, 0x9E], [0x2E542])
            assert get(controller + 8)[0] == 10
            feedback_side, feedback_value = side, 1
            archive.call(0x32D2E2, packet, 0xD3)
            archive.call(0x148F1C, listener + 0x28 + 0x90, packet)
            report(2, 12, [0xB1], [0x332BC])
            if not release_exit:
                clock_time = 0.1
                report(2, 0, [], [])
            else:
                clock_time = 0.401
            report(3, 0 if release_exit else 4, [0xB1, 0x9E], [0x332BC])
            assert get(controller + 8)[0] == 5
            assert get(controller + 0x2C)[0] == 27_500_000
            report(4, 0, [0xB1], [0x2E542])
        print("8 full report sequences passed for wheel routing across S4 stripe and grid modes.")

    try:
        if grid_pads:
            verify_grid_pads()
            return
        if wheel_order:
            verify_wheel_order()
            return
        if grid_gestures:
            verify_grid_gestures()
            return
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
    archive = ArchiveStretch([])
    try:
        replay(archive, grid_gestures="--grid-gestures" in argv[2:], wheel_order="--wheel-order" in argv[2:],
               grid_pads="--grid-pads" in argv[2:])
    finally:
        archive.accelerate.close()
