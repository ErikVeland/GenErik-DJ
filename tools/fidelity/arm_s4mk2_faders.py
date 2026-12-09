"""Replay S4 MK2 channel and crossfader reports through TDJ1 calibration."""

from struct import pack, pack_into

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import as_float, float_word
from arm_hotcue_launch import arm, get, put, regs
from compare_key_lock import ArchiveStretch


def replay(archive):
    allocate = archive.allocate
    accessory, analogue, report, sink, vtable, action, message, mapping = (
        allocate(0x400) for _ in range(8)
    )
    field, analogue_dispatch, message_dispatch = (allocate(4) for _ in range(3))
    indices = (0, 24, 25)
    callbacks = (0x156840, 0x156998, 0x156A06)
    bounds = ((512, 2560), (200, 3800), (320, 3804))
    report_data = bytearray([255] * 192)
    for offset, (lower, upper) in zip((188, 164, 168), bounds):
        pack_into("<HH", report_data, offset, lower, upper)

    put(accessory + 0x38, sink)
    put(accessory + 0x5C, analogue, analogue + 36 * 28)
    put(sink, vtable)
    put(vtable + 0x10, analogue_dispatch | 1)
    put(vtable + 0x18, message_dispatch | 1)
    put(action + 4, mapping)
    put(mapping + 0x10, sink)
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

    def read_field(getter, key):
        archive.call(getter, message, key, field)
        assert arm.reg_read(regs[0]) == 1, (hex(get(message)[0]), key)
        return get(field)[0]

    try:
        for index in range(36):
            put(analogue + index * 28, 0, 4095, 0, 1, -999, 0, 0)
        for block in range(6):
            arm.mem_write(report, bytes(report_data[block * 32:(block + 1) * 32]))
            archive.call(0x169D68, accessory, 0xD0 + block, report, 32)
            assert arm.reg_read(regs[0]) == 1
        archive.call(0x169FBE, accessory)
        assert [get(analogue + index * 28, 2) for index in indices] == list(bounds)
        arm.mem_write(report, bytes(98))

        previous = [None] * 3
        packets = 0
        for step in range(4096):
            changed.clear()
            expected = []
            for fader, (index, (lower, upper)) in enumerate(zip(indices, bounds)):
                raw = 4095 - step if fader == 2 else step
                arm.mem_write(report + 26 + index * 2, pack("<H", raw))
                lower, upper = lower + 16, upper - 16
                value = (min(upper, max(lower, raw)) - lower) / (upper - lower)
                if value != previous[fader]:
                    expected.append((fader, float_word(value)))
                previous[fader] = value
            archive.call(0x169D68, accessory, 1, report, 98)
            assert changed == expected, (step, changed, expected)
            for fader, value in changed:
                put(field, value)
                archive.call(callbacks[fader], action, field)
                assert len(commands) == 1
                arm.mem_write(message, commands.pop())
                if fader:
                    assert get(message)[0] == 0xF
                    assert read_field(0x32D996, 2) == fader - 1
                    assert read_field(0x32DA30, 7) == value
                else:
                    assert get(message)[0] == 0x1A
                    assert read_field(0x32DA30, 8) == float_word(2 * as_float(value) - 1)
                packets += 1
        print(f"12,288 raw fader positions passed. Verified {packets} TDJ1 mixer messages.")
    finally:
        for hook in hooks:
            arm.hook_del(hook)


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay(archive)
    finally:
        archive.accelerate.close()
