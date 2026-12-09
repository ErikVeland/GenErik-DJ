"""Replay S4 MK2 gain reports and the resulting TDJ1 trim commands."""

from itertools import product
from struct import pack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import as_float, float_word
from arm_hotcue_launch import arm, get, put, regs, root
from compare_key_lock import ArchiveStretch


def replay(archive):
    allocate = archive.allocate
    accessory, buttons, encoders, report, sink, vtable, mapping, action = (
        allocate(0x200) for _ in range(8)
    )
    field, message = allocate(4), allocate(0xCC)
    deck, peer, entries = (allocate(0x100) for _ in range(3))
    button_dispatch, encoder_dispatch, message_dispatch = (allocate(4) for _ in range(3))
    put(accessory + 0x38, sink)
    put(accessory + 0x44, buttons, 71)
    put(accessory + 0x50, encoders, encoders + 7 * 4)
    put(sink, vtable)
    put(vtable + 8, button_dispatch | 1)
    put(vtable + 0x14, encoder_dispatch | 1, message_dispatch | 1)
    put(mapping + 0x80, sink)
    put(action + 4, mapping)
    put(root + 0x7F4, entries, entries + 8)
    put(entries, entries + 8, entries + 12, deck, peer)
    put(deck + 0xC, 0)
    put(peer + 0xC, 1)
    put(deck + 0x4C, 100)
    put(peer + 0x4C, 101)
    gains = tuple(root + 0xAAC + side * 0x1B8 + 0x1A8 for side in range(2))
    moved, commands, trim = [], [], []

    def collect(cpu, address, _size, _context):
        _, index, value = (cpu.reg_read(reg) for reg in regs[:3])
        if address == message_dispatch:
            commands.append(bytes(cpu.mem_read(index, 0xCC)))
        elif address == 0x16F546:
            trim.append((index, value))
        else:
            moved.append((address, index, value))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hooks = [
        arm.hook_add(UC_HOOK_CODE, collect, begin=address, end=address)
        for address in (button_dispatch, encoder_dispatch, message_dispatch, 0x16F546)
    ]

    def feed(a, b, pressed=0):
        moved.clear()
        commands.clear()
        arm.mem_write(report + 16, bytes([pressed]))
        arm.mem_write(report + 22, bytes([a << 4, b]))
        archive.call(0x169D68, accessory, 1, report, 98)
        for dispatch, index, value in moved:
            if dispatch == button_dispatch and index in (69, 70):
                callback = (0x15887C, 0x1588F6)[index - 69]
            elif dispatch == encoder_dispatch and index in (5, 6):
                callback = (0x15867C, 0x1586EC)[index - 5]
            else:
                continue
            put(field, value)
            archive.call(callback, action, field)
        return commands

    def fields(command):
        arm.mem_write(message, command)
        kind = get(message)[0]
        archive.call(0x32D996, message, 2, field)
        side = get(field)[0]
        field_id, getter = (0xD, 0x32D996) if kind == 0xE else (7, 0x32DA30)
        archive.call(getter, message, field_id, field)
        return kind, side, get(field)[0]

    try:
        cases = 0
        for initial, previous, following in product((0, 0.04, 1, 3.96, 4), range(16), range(16)):
            put(encoders, *([-999] * 7))
            assert feed(previous, previous) == []
            for gain in gains:
                put(gain, float_word(initial))
            delta = following - previous
            if delta > 8:
                delta -= 16
            elif delta <= -8:
                delta += 16
            result = feed(following, following)
            assert len(result) == 2 * (delta != 0)
            trim.clear()
            for side, command in enumerate(result):
                assert fields(command) == (0xE, side, delta & 0xFFFFFFFF), (previous, following, fields(command))
                archive.call(0x5FC30, root, message)
                old = as_float(float_word(initial))
                step = as_float(float_word(0.1))
                target = float_word(min(4, max(0, old + (step if delta > 0 else -step))))
                assert get(gains[side])[0] == target
                assert trim[-1] == (100 + side, target)
            cases += 1

        assert [fields(command) for command in feed(1, 1, 0x60)] == [
            (0xD, 0, float_word(1)),
            (0xD, 1, float_word(1)),
            (0xE, 0, 2),
            (0xE, 1, 2),
        ]
        assert feed(1, 1, 0x60) == []
        assert feed(1, 1) == []
        print(f"{cases} paired S4 report and trim cases passed. Press sends unity before turns. Hold and release send no reset.")
    finally:
        for hook in hooks:
            arm.hook_del(hook)


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay(archive)
    finally:
        archive.accelerate.close()
