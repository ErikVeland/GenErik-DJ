"""Replay the six calibrated S4 MK2 EQ controls and their effect messages."""

from struct import pack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import as_float, float_word
from arm_hotcue_launch import arm, get, put, regs
from arm_s4mk2_filter import centred_position
from compare_key_lock import ArchiveStretch


def replay(archive):
    allocate = archive.allocate
    accessory, analogue, report, sink, vtable, action, message, mapping, values = (
        allocate(0x200) for _ in range(9)
    )
    field, analogue_dispatch, message_dispatch = (allocate(4) for _ in range(3))
    indices = (8, 9, 10, 12, 13, 14)
    callbacks = (0x156A7C, 0x156B18, 0x156BB4, 0x156C50, 0x156CEC, 0x156D88)
    calibration = tuple((100 + i * 20, 2048 + (i - 3) * 17, 3900 - i * 11) for i in range(6))
    put(accessory + 0x38, sink)
    put(accessory + 0x5C, analogue, analogue + 15 * 28)
    put(sink, vtable)
    put(sink + 0x24, values)
    put(vtable + 0x10, analogue_dispatch | 1)
    put(vtable + 0x18, message_dispatch | 1)
    put(action + 4, mapping, sink)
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
        assert arm.reg_read(regs[0]) == 1
        return get(field)[0]

    try:
        for index in range(15):
            put(analogue + index * 28, 0, 4095, 2048, 0, -999, 0, 0)
        for index, (minimum, middle, maximum) in zip(indices, calibration):
            put(analogue + index * 28, minimum, maximum, middle)
            put(values + index * 4, float_word(0.5))
        previous = [None] * 6
        packets = 0
        for step in range(4096):
            changed.clear()
            expected = []
            for knob, index in enumerate(indices):
                raw = step if knob % 2 == 0 else 4095 - step
                arm.mem_write(report + 26 + index * 2, pack("<H", raw))
                value = centred_position(raw, *calibration[knob])
                if value != previous[knob]:
                    expected.append((knob, value))
                previous[knob] = value
            archive.call(0x169D68, accessory, 1, report, 98)
            assert len(changed) == len(expected), (step, changed, expected)
            for (knob, value), (expected_knob, position) in zip(changed, expected):
                assert knob == expected_knob and abs(as_float(value) - position) < 1e-7
                put(field, value)
                archive.call(callbacks[knob], action, field)
                assert len(commands) == 1
                arm.mem_write(message, commands.pop())
                side = knob // 3
                assert get(message)[0] == 0x55
                assert read_field(0x32D996, 2) == side
                assert read_field(0x32D996, 0x4D) == 3
                for axis, band in enumerate((2, 0, 1)):
                    band_index = side * 3 + band
                    previous_value = get(values + indices[band_index] * 4)[0]
                    assert read_field(0x32DA30, 0x46 + axis) == (value if band_index == knob else previous_value)
                put(values + indices[knob] * 4, value)
                packets += 1
        print(f"24,576 raw EQ positions passed. Verified {packets} three-band messages.")
    finally:
        for hook in hooks:
            arm.hook_del(hook)


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay(archive)
    finally:
        archive.accelerate.close()
