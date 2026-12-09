"""Replay S4 MK2 FX knob reports and inspect their effect parameter packets."""

from struct import pack, pack_into

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R4, UC_ARM_REG_SP

from arm_channel_filter import as_float, float_word
from arm_hotcue_launch import arm, get, put, regs, stack
from arm_s4mk2_filter import centred_position
from compare_key_lock import ArchiveStretch


def replay(archive):
    allocate = archive.allocate
    accessory, analogue, report, sink, vtable, action, message, mapping, values = (
        allocate(0x600) for _ in range(9)
    )
    field, analogue_dispatch, message_dispatch, button_dispatch = (allocate(4) for _ in range(4))
    button_state, notification = allocate(12), allocate(0x20)
    callbacks = (0x156F9C, 0x15721C, 0x1572B8, 0x157354, 0x15706E, 0x1573F0, 0x15748C, 0x157528)
    calibration = tuple((100 + i * 20, 2048 + (i - 3) * 17, 3900 - i * 11) for i in range(8))

    put(accessory + 0x38, sink)
    put(accessory + 0x5C, analogue, analogue, analogue + 36 * 28)
    archive.call(0x16C272, accessory + 0x5C, 36)
    put(sink, vtable)
    put(sink + 0x10, sink)
    put(sink + 0x24, values)
    put(vtable + 8, button_dispatch | 1)
    put(vtable + 0x10, analogue_dispatch | 1)
    put(vtable + 0x18, message_dispatch | 1)
    put(action + 4, mapping, sink)
    put(mapping + 0x10, sink)
    put(mapping + 0x24, values)
    put(mapping + 0x80, sink)
    for index in range(36):
        put(values + index * 4, float_word(0.5))
    raw_calibration = bytearray([255] * 192)
    for knob, limits in enumerate(calibration):
        pack_into("<3H", raw_calibration, 14 + 6 * knob, *limits)
    for block in range(6):
        arm.mem_write(report, bytes(raw_calibration[block * 32:(block + 1) * 32]))
        archive.call(0x169D68, accessory, 0xD0 + block, report, 32)
    archive.call(0x169FBE, accessory)
    for knob, (minimum, middle, maximum) in enumerate(calibration):
        assert get(analogue + (28 + knob) * 28, 4) == (minimum, maximum, middle, 0)
    arm.mem_write(report, bytes(98))
    changed, commands, buttons = [], [], []

    def collect(cpu, address, _size, _context):
        _, index, value = (cpu.reg_read(reg) for reg in regs[:3])
        if address == message_dispatch:
            commands.append(bytes(cpu.mem_read(index, 0xCC)))
        elif address == analogue_dispatch and 28 <= index < 36:
            changed.append((index - 28, value))
        elif address == button_dispatch:
            buttons.append((index, value))
        # Slot selection is supplied by the fixture at the mapping state refresh.
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hooks = [
        arm.hook_add(UC_HOOK_CODE, collect, begin=address, end=address)
        for address in (analogue_dispatch, message_dispatch, button_dispatch, 0x15D5DA)
    ]

    def read_field(getter, key):
        archive.call(getter, message, key, field)
        assert arm.reg_read(regs[0]) == 1
        return get(field)[0]

    try:
        previous = [None] * 8
        packets = 0
        for step in range(4096):
            changed.clear()
            expected = []
            for knob in range(8):
                raw = step if knob % 2 == 0 else 4095 - step
                arm.mem_write(report + 82 + 2 * knob, pack("<H", raw))
                value = centred_position(raw, *calibration[knob])
                if value != previous[knob]:
                    expected.append((knob, value))
                previous[knob] = value
            archive.call(0x169D68, accessory, 1, report, 98)
            assert len(changed) == len(expected), (step, changed, expected)
            for (knob, value), (expected_knob, position) in zip(changed, expected):
                assert knob == expected_knob and abs(as_float(value) - position) < 1e-7
                side, control = divmod(knob, 4)
                selected = (step + side) % 3
                put(mapping + 0x90 + side * 0x1B8 + 0x18, selected)
                put(field, value)
                archive.call(callbacks[knob], action, field)
                assert len(commands) == 1
                arm.mem_write(message, commands.pop())
                assert get(message)[0] == 0x55
                assert read_field(0x32D996, 2) == side
                assert read_field(0x32D996, 0x4D) == (control - 1 if control else selected)
                x, y = (value, get(values + (28 + 4 * side) * 4)[0]) if control else (
                    get(values + (29 + 4 * side + selected) * 4)[0], value
                )
                assert read_field(0x32DA30, 0x46) == x
                assert read_field(0x32DA30, 0x47) == y
                put(values + (28 + knob) * 4, value)
                packets += 1
        print(f"32,768 raw FX positions and {packets} effect parameter messages passed.")

        put(accessory + 0x44, button_state, 74)
        for offset, mask, bit, side, panel, callback in (
            (17, 2, 73, 0, 0, 0x158F8E), (15, 128, 63, 1, 0, 0x15901C),
            (17, 1, 72, 0, 1, 0x1590AA), (15, 64, 62, 1, 1, 0x159138),
        ):
            for visible in (0, 1):
                arm.mem_write(mapping + 0x90 + side * 0x1B8 + 0x155 + panel, bytes([visible]))
                for pressed in (1, 0):
                    buttons.clear()
                    arm.mem_write(report + offset, bytes([mask if pressed else 0]))
                    archive.call(0x169D68, accessory, 1, report, 98)
                    assert buttons == [(bit, pressed)]
                    put(field, pressed)
                    archive.call(callback, action, field)
                    assert len(commands) == pressed
                    if pressed:
                        arm.mem_write(message, commands.pop())
                        tag = get(message)[0]
                        assert tag == 0x88 + panel
                        assert read_field(0x32D996, 2) == side
                        assert read_field(0x32DBF6, 0xB) & 0xFF == 1 - visible
                        put(stack + 0x30, tag)
                        arm.reg_write(UC_ARM_REG_SP, stack)
                        arm.reg_write(UC_ARM_REG_R4, notification)
                        arm.emu_start(0x5626D, 0x56278, count=16)
                        assert arm.reg_read(UC_ARM_REG_PC) == 0x56278
                        assert arm.mem_read(notification + 0x1C, 1)[0] == 1 - panel
        print("16 FX Assign cases passed. Button 1 toggles Effects and button 2 toggles EQ.")
    finally:
        for hook in hooks:
            arm.hook_del(hook)


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay(archive)
    finally:
        archive.accelerate.close()
