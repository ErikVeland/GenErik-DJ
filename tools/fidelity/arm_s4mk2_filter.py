"""Replay calibrated S4 MK2 filter reports and TDJ1's effect messages."""

from itertools import product
from struct import pack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import as_float, float_word
from arm_hotcue_launch import arm, get, put, regs
from compare_key_lock import ArchiveStretch


def replay(archive):
    allocate = archive.allocate
    accessory, analogue, report, sink, vtable, action, message = (allocate(0x200) for _ in range(7))
    mapping, field = allocate(0x450), allocate(4)
    analogue_dispatch, message_dispatch = allocate(4), allocate(4)
    put(accessory + 0x38, sink)
    put(accessory + 0x5C, analogue, analogue + 16 * 28)
    put(sink, vtable)
    put(vtable + 0x10, analogue_dispatch | 1)
    put(vtable + 0x18, message_dispatch | 1)
    put(mapping + 0x80, sink)
    put(mapping + 0x430, 0x3C75C28F)
    put(action + 4, mapping)
    calibration = ((200, 2048, 3750), (300, 2000, 3900))
    indices, callbacks = (11, 15), (0x156E1C, 0x156ED8)
    changed, commands = [], []

    def collect(cpu, address, _size, _context):
        _, index, value = (cpu.reg_read(reg) for reg in regs[:3])
        if address == message_dispatch:
            commands.append(bytes(cpu.mem_read(index, 0xCC)))
        elif index in indices:
            changed.append((indices.index(index), value))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hooks = [
        arm.hook_add(UC_HOOK_CODE, collect, begin=address, end=address)
        for address in (analogue_dispatch, message_dispatch)
    ]

    def read_field(command, getter, key):
        arm.mem_write(message, command)
        assert get(message)[0] == 0x55
        archive.call(getter, message, key, field)
        assert arm.reg_read(regs[0]) == 1
        return get(field)[0]

    def feed(a, b):
        changed.clear()
        commands.clear()
        arm.mem_write(report + 48, pack("<H", a))
        arm.mem_write(report + 56, pack("<H", b))
        archive.call(0x169D68, accessory, 1, report, 98)
        result = []
        for side, value in changed:
            put(field, value)
            archive.call(callbacks[side], action, field)
            enable, cutoff = commands
            commands.clear()
            for command in (enable, cutoff):
                assert read_field(command, 0x32D996, 2) == side
                assert read_field(command, 0x32D996, 0x4D) == 4
            active = read_field(enable, 0x32DBF6, 0x4A) & 0xFF
            assert read_field(cutoff, 0x32DA30, 0x46) == value
            result.append((side, as_float(value), active))
        return result

    def position(raw, minimum, middle, maximum):
        if raw < middle - 32:
            return (max(minimum + 16, raw) - minimum - 16) / (2 * (middle - minimum - 48))
        if raw > middle + 32:
            return 0.5 + (min(maximum - 16, raw) - middle - 32) / (2 * (maximum - middle - 48))
        return 0.5

    try:
        for index in range(16):
            put(analogue + index * 28, 0, 4095, 2048, 0, -999, 0, 0)
        for index, (minimum, middle, maximum) in zip(indices, calibration):
            put(analogue + index * 28, minimum, maximum, middle)
        previous = [None, None]
        for a, b in zip(range(4096), range(4095, -1, -1)):
            expected = []
            for side, raw in enumerate((a, b)):
                value = position(raw, *calibration[side])
                if value != previous[side]:
                    expected.append((side, value, abs(as_float(float_word(value)) - 0.5) > as_float(0x3D75C28F)))
                previous[side] = value
            actual = feed(a, b)
            assert len(actual) == len(expected), (a, b, actual, expected)
            for (side, value, active), (expected_side, target, enabled) in zip(actual, expected):
                assert side == expected_side and abs(value - target) < 1e-7 and active == enabled, (
                    a, b, actual, expected
                )
        for side, value in product(range(2), (0.44, 0.440001, 0.5, 0.56, 0.560001)):
            put(field, float_word(value))
            archive.call(callbacks[side], action, field)
            enabled = read_field(commands[0], 0x32DBF6, 0x4A) & 0xFF
            assert enabled == (value in (0.44, 0.56, 0.560001))
            commands.clear()
        print("8192 raw filter positions and 10 normalized boundary cases passed.")
    finally:
        for hook in hooks:
            arm.hook_del(hook)


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay(archive)
    finally:
        archive.accelerate.close()
