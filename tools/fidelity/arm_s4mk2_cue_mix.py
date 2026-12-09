"""Replay the front-panel Cue Mix and microphone controls from TDJ1 defaults."""

from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import as_float, float_word
from arm_hotcue_launch import arm, get, put, regs
from arm_output_buses import OutputBuses
from arm_s4mk2_filter import centred_position
from compare_key_lock import ArchiveStretch


def divide_signed(low, high, denominator_low, denominator_high):
    numerator = (high << 32) | low
    if high & (1 << 31):
        numerator -= 1 << 64
    denominator = (denominator_high << 32) | denominator_low
    quotient = abs(numerator) // denominator
    if numerator < 0:
        quotient = -quotient
    return quotient & 0xFFFFFFFF, (quotient >> 32) & 0xFFFFFFFF


def replay(archive):
    allocate = archive.allocate
    accessory, analogue, report, sink, vtable, action, message, mapping = (
        allocate(0x400) for _ in range(8)
    )
    field, analogue_dispatch, message_dispatch = (allocate(4) for _ in range(3))
    put(accessory + 0x38, sink)
    put(accessory + 0x5C, analogue, analogue, analogue + 36 * 28)
    archive.call(0x16C272, accessory + 0x5C, 36)
    assert get(accessory + 0x60)[0] == analogue + 36 * 28
    minimum, maximum, middle, linear = get(analogue + 3 * 28, 4)
    assert (minimum, maximum, middle, linear) == (16, 4080, 2048, 0)
    assert get(analogue + 4 * 28, 4) == (minimum, maximum, middle, linear)
    put(sink, vtable)
    put(vtable + 0x10, analogue_dispatch | 1)
    put(vtable + 0x18, message_dispatch | 1)
    put(action + 4, mapping)
    put(mapping + 0x10, sink)
    changed, commands = [], []
    bus = OutputBuses()
    archive.imports[0x5D04CC] = divide_signed

    def collect(cpu, address, _size, _context):
        _, index, value = (cpu.reg_read(reg) for reg in regs[:3])
        if address == message_dispatch:
            commands.append(bytes(cpu.mem_read(index, 0xCC)))
        elif index in (3, 4):
            changed.append((index, value))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hooks = [
        arm.hook_add(UC_HOOK_CODE, collect, begin=address, end=address)
        for address in (analogue_dispatch, message_dispatch)
    ]

    def feed(raw):
        changed.clear()
        arm.mem_write(report + 32, pack("<2H", raw, raw))
        archive.call(0x169D68, accessory, 1, report, 98)
        return changed

    try:
        previous = None
        packets = 0
        heard = []
        bus.controls(1, 1, 0, reset=True)
        for raw in range(4096):
            position = centred_position(raw, minimum, middle, maximum)
            actual = feed(raw)
            if position == previous:
                assert actual == []
                continue
            previous = position
            assert [index for index, _ in actual] == [3, 4]
            for (index, value), callback, tag in zip(actual, (0x1575BC, 0x1599C8), (0x1E, 3)):
                assert abs(as_float(value) - position) < 1e-7
                put(field, value)
                archive.call(callback, action, field)
                assert len(commands) == 1
                arm.mem_write(message, commands.pop())
                assert get(message)[0] == tag
                archive.call(0x32DA30, message, 7, field)
                assert arm.reg_read(regs[0]) == 1 and get(field)[0] == value
                packets += 1
                if index == 4:
                    archive.call(0x16FF30, bus.engine, field)
                    mic_gain = unpack("<H", arm.mem_read(bus.engine + 0x186, 2))[0]
                    assert mic_gain == int(as_float(float_word(32767 * as_float(value))))
                elif position in (0, 0.25, 0.5, 0.75, 1):
                    archive.call(0x16FF7A, bus.engine, field)
                    bus.render_output(64)
                    rendered = bus.render_output(64)
                    expected = (1 << 19, 1 << 18,
                                int(min(1, 2 * position) * (1 << 19) + min(1, 2 * (1 - position)) * (1 << 17)))
                    assert all(channel == (target,) * 64 for channel, target in zip(rendered, (*expected, expected[2] // 2)))
                    heard.append(position)
        assert heard == [0, 0.25, 0.5, 0.75, 1]
        print(f"8,192 raw positions, {packets} front-panel messages and five stereo cue blends passed.")
    finally:
        for hook in hooks:
            arm.hook_del(hook)


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay(archive)
    finally:
        archive.accelerate.close()
