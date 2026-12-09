"""Replay the original Z1 Cue Mix and Filter/FX commands."""
from itertools import product
from struct import pack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import float_word
from arm_hotcue_launch import arm, get, put, regs
from arm_output_buses import OutputBuses
from arm_s4mk2_cue_mix import divide_signed
from compare_key_lock import ArchiveStretch

FILTER = 4
EFFECT = 1
KNOB = (0x15BAB0, 0x15BB1E)
BUTTON = (0x15B814, 0x15B882)


def replay(archive):
    alloc = archive.allocate
    mapping = alloc(0x900)
    action, field, controls, buttons, sink, vtable, dispatch, message, filter_bits, effect_bits = (
        alloc(0x100) for _ in range(10)
    )
    put(action + 4, mapping)
    put(mapping + 0x24, controls)
    put(mapping + 0x30, buttons)
    put(mapping + 0x80, sink)
    put(mapping + 0x438, filter_bits)
    put(mapping + 0x444, effect_bits)
    put(sink, vtable)
    put(vtable + 0x18, dispatch | 1)
    arm.mem_write(mapping + 0x435, b"\x01")
    for side in range(2):
        put(mapping + 0x90 + 0x18 + side * 0x1B8, EFFECT)
    archive.imports[0x5D04CC] = divide_signed
    commands = []
    bus = OutputBuses()

    def capture(cpu, address, _size, _context):
        if address == dispatch:
            commands.append(bytes(cpu.mem_read(cpu.reg_read(regs[1]), 0xCC)))
        # Deck state normally comes from the UI. This fixture supplies that state.
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def consume(callback, bits):
        commands.clear()
        put(field, bits)
        archive.call(callback, action, field)
        return list(commands)

    def read(command, tag, key, getter=0x32D996):
        arm.mem_write(message, command)
        assert get(message)[0] == tag, (hex(get(message)[0]), hex(tag))
        archive.call(getter, message, key, field)
        assert arm.reg_read(regs[0]) == 1, hex(key)
        return get(field)[0]

    def effect_command(command, tag, side, slot, value, key, getter):
        assert read(command, tag, 2) == side
        assert read(command, tag, 0x4D) == slot
        assert read(command, tag, key, getter) == value

    hooks = [
        arm.hook_add(UC_HOOK_CODE, capture, begin=address, end=address)
        for address in (0x15D5DA, dispatch)
    ]
    try:
        for side, fx in product(range(2), (False, True)):
            state = mapping + 0x460 + side * 0x1B8
            arm.mem_write(state + 0x1B0, bytes((fx,)))
            for step in range(4096):
                value = float_word(step / 4095)
                cutoff, = consume(KNOB[side], value)
                effect_command(cutoff, 0x55, side, EFFECT if fx else FILTER, value, 0x46, 0x32DA30)
            for on in (False, True):
                put(buttons, 0)
                put(effect_bits if fx else filter_bits, 0 if on else 1 << side)
                enable, disable, _ = consume(BUTTON[side], 1)
                effect_command(enable, 0x58, side, EFFECT if fx else FILTER, int(on), 0x4A, 0x32DBF6)
                effect_command(disable, 0x58, side, FILTER if fx else EFFECT, 0, 0x4A, 0x32DBF6)
                assert consume(BUTTON[side], 0) == []

            put(buttons, 2)
            value = float_word(0.75)
            put(controls + 4 * (4 + 5 * side), value)
            disable, refresh, mode, amount, cutoff = consume(BUTTON[side], 1)
            effect_command(disable, 0x58, side, EFFECT if fx else FILTER, 0, 0x4A, 0x32DBF6)
            assert read(refresh, 0x34, 2) == side
            assert read(mode, 0x86, 2) == side
            assert read(mode, 0x86, 0x32, 0x32DBF6) == int(not fx)
            effect_command(amount, 0x55, side, EFFECT, value, 0x46, 0x32DA30)
            effect_command(cutoff, 0x55, side, FILTER, value, 0x46, 0x32DA30)

        bus.controls(1, 1, 0, reset=True)
        for position in (0, 0.25, 0.5, 0.75, 1):
            [blend] = consume(0x15BA42, float_word(position))
            value = read(blend, 0x1E, 7, 0x32DA30)
            assert value == float_word(position)
            put(field, value)
            archive.call(0x16FF7A, bus.engine, field)
            bus.render_output(64)
            rendered = bus.render_output(64)
            mixed = int(min(1, 2 * position) * (1 << 19) + min(1, 2 * (1 - position)) * (1 << 17))
            assert rendered == tuple((target,) * 64 for target in (1 << 19, 1 << 18, mixed, mixed // 2))
        print("16,384 filter and FX knob positions, eight ON presses and releases, four mode switches and five Cue Mix renders passed.")
    finally:
        for hook in hooks:
            arm.hook_del(hook)


if __name__ == "__main__":
    ref = ArchiveStretch(b"")
    try:
        replay(ref)
    finally:
        ref.accelerate.close()
