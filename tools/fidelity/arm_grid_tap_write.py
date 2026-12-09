"""Trace fixed-grid waveform taps to the archived bar-origin write."""

import json
from struct import pack, unpack

from arm_hotcue_launch import arm, deck, get, message, pair, peer, put, regs, root, sentinel, stack
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import (
    UC_ARM_REG_D8, UC_ARM_REG_D9, UC_ARM_REG_FP, UC_ARM_REG_LR, UC_ARM_REG_PC,
    UC_ARM_REG_R7, UC_ARM_REG_R8, UC_ARM_REG_SL, UC_ARM_REG_SP,
)


CLOCK_RATE = 10_000_000
ENGINE_DECK_ID = 2
output = peer
field = output + 0xD0
worker_frame = root + 0x9000
zero = root + 0x9040


def words(value):
    return unpack("<II", pack("<q", value))


def double_bits(value):
    return unpack("<Q", pack("<d", value))[0]


def ret(cpu):
    cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))


def call(entry, *args, patches=None, instruction_limit=5000):
    for reg, value in zip(regs, (*args, 0, 0, 0, 0)):
        arm.reg_write(reg, value)
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
    hooks = [
        arm.hook_add(UC_HOOK_CODE, action, begin=address, end=address)
        for address, action in (patches or {}).items()
    ]
    try:
        arm.emu_start(entry | 1, sentinel, count=instruction_limit)
        assert arm.reg_read(UC_ARM_REG_PC) == sentinel
    finally:
        for hook in hooks:
            arm.hook_del(hook)


def skip_host_runtime(cpu, _address, _size, _data):
    ret(cpu)


def clear_message(cpu, _address, _size, _data):
    address, byte, count, _ = (cpu.reg_read(reg) for reg in regs)
    cpu.mem_write(address, bytes([byte]) * count)
    ret(cpu)


def convert(cpu, address, _size, _data):
    arguments = tuple(cpu.reg_read(reg) for reg in regs[:2])
    result = (unpack("<II", pack("<d", float(pair(*arguments)))) if address == 0x5D054C
              else words(int(unpack("<d", pack("<II", *arguments))[0])))
    for reg, value in zip(regs, result):
        cpu.reg_write(reg, value)
    ret(cpu)


conversions = {0x5D050C: convert, 0x5D054C: convert}


def translate(event, source, interval, ordinal, locked):
    arm.mem_write(root, bytes(0x8000))
    put(root, deck)
    put(deck + 8, ENGINE_DECK_ID)
    arm.mem_write(root + 0xBD, bytes((locked,)))
    call(0x32D302, message, event, ENGINE_DECK_ID, patches={0x5D0F9C: clear_message})
    if source is not None:
        call(0x32D5F4, message, 0x19, *words(source))
    if interval is not None:
        call(0x32D5F4, message, 0x1A, *words(interval))
    if ordinal is not None:
        call(0x32D326, message, 0x27, ordinal)
    call(0x32648, root, message, 0, output, patches={
        0x5D045C: skip_host_runtime, 0x5D047C: skip_host_runtime,
    })
    if get(output)[0] == 0:
        return None
    assert get(output)[0] == 0x37
    result = {}
    for name, address, getter in (
        ("source", 0x19, 0x32DC90), ("interval", 0x1A, 0x32DC90),
        ("index", 0x58, 0x32D736), ("deck", 1, 0x32D736),
    ):
        put(field, 0, 0)
        call(getter, output, address, field)
        if arm.reg_read(regs[0]) == 1:
            result[name] = pair(*get(field, 2))
    return result


def engine_route():
    # Supply the already copied command and empty automatic-fit fields.
    arm.mem_write(stack, bytes(0x1600))
    arm.mem_write(stack + 0x1204, bytes(arm.mem_read(output, 0xCC)))
    for reg, value in ((UC_ARM_REG_FP, root), (UC_ARM_REG_R8, stack + 0xC88),
                       (UC_ARM_REG_SL, stack + 0x11F4)):
        arm.reg_write(reg, value)
    result = []

    def capture(cpu, address, _size, _data):
        _, selected_deck, low, high = (cpu.reg_read(reg) for reg in regs)
        result.append({
            "worker": "signed interval" if address == 0x5B030 else "numbered selection",
            "deck": selected_deck,
            "argument": pair(low, high) if address == 0x5B030 else low,
        })
        cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)

    def unchanged(cpu, _address, _size, _data):
        cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)

    call(0x58044, patches={**conversions, 0x5B030: capture, 0x5B5F0: capture, 0x59638: unchanged})
    return result[0] if result else None


def write_origin(anchor_ticks, interval, sample_rate):
    # Isolate the direct grid calculation after lookup of the saved record.
    put(worker_frame + 0x14, zero)
    put(zero, 0, 0)
    put(stack + 0x30, *words(interval))
    for reg, value in (
        (UC_ARM_REG_R7, worker_frame), (UC_ARM_REG_FP, zero),
        (UC_ARM_REG_R8, ENGINE_DECK_ID), (UC_ARM_REG_D8, double_bits(sample_rate)),
        (UC_ARM_REG_D9, double_bits(CLOCK_RATE)),
    ):
        arm.reg_write(reg, value)
    written = []

    def capture(cpu, _address, _size, _data):
        written.append(pair(*get(cpu.reg_read(regs[0]) + 0x18, 2)))
        cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)

    call(0x5B154, *words(anchor_ticks), patches={**conversions, 0x5B1AC: capture})
    return written[0]


def main():
    cases = []
    for rate in (44_100, 48_000):
        for period in (5_000_000, 4_000_000, 3_750_000):
            for ordinal in range(-1, 5):
                interval = ordinal * period
                # Supply different timestamps after the release gate assigns the interval.
                for source in (25_000_000, 44_000_000):
                    command = translate(0x94, source, interval, None, False)
                    assert command == {"interval": interval, "deck": ENGINE_DECK_ID}, command
                    route = engine_route()
                    if interval == 0:
                        assert route is None, route
                        written = None
                    else:
                        assert route == {"worker": "signed interval", "deck": ENGINE_DECK_ID, "argument": interval}, route
                        written = write_origin(20_000_000, interval, rate)
                        expected = ((20_000_000 + interval) * rate + CLOCK_RATE // 2) // CLOCK_RATE
                        assert written == expected, written
                    cases.append([rate, period, ordinal, source, route, written])
    for ordinal in range(5):
        command = translate(0xA9, None, None, ordinal, False)
        if ordinal < 4:
            assert command == {"index": ordinal, "deck": ENGINE_DECK_ID}, command
            route = engine_route()
            assert route == ({"worker": "numbered selection", "deck": ENGINE_DECK_ID, "argument": ordinal}
                             if ordinal else None), route
        else:
            assert command is None, command
    assert translate(0x94, 22_000_000, 5_000_000, None, True) is None
    assert translate(0xA9, None, None, 1, True) is None
    print(json.dumps({"waveformTap": cases, "numberedSelections": 5, "lockedControls": 2}, indent=2))


if __name__ == "__main__":
    main()
