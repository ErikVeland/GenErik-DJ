"""Replay S4 MK2 tempo reports and their shared TDJ1 tempo dispatcher."""

from struct import pack, pack_into
import sys

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import as_float, float_word
from arm_hotcue_controller_clock import BRIDGE_POINTER
from arm_hotcue_launch import arm, get, put, regs
from arm_hotcue_tempo_fader import main as hotcue_replay
from arm_scratch_release_cache import increment
from compare_key_lock import ArchiveStretch


FADERS = (0x157628, 0x157696)


def replay(archive):
    allocate = archive.allocate
    accessory, analogue, report, sink, vtable, action, mapping = (allocate(0x400) for _ in range(7))
    field, dispatch, message, queue = allocate(4), allocate(4), allocate(0xCC), allocate(0xCC00)
    provider = get(BRIDGE_POINTER)[0]
    archive.imports[0x5D03DC] = increment
    put(provider + 8, queue, 0, 0)
    put(accessory + 0x38, sink)
    put(accessory + 0x5C, analogue, analogue + 36 * 28)
    put(sink, vtable)
    put(vtable + 0x10, dispatch | 1)
    put(action + 4, mapping)
    bounds = ((200, 3800), (300, 3700))
    raw_calibration = bytearray([255] * 192)
    pack_into("<4H", raw_calibration, 180, *bounds[0], *bounds[1])
    changed = []

    def collect(cpu, address, _size, _context):
        _, index, value = (cpu.reg_read(reg) for reg in regs[:3])
        if index in (1, 2):
            changed.append((index - 1, value))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hook = arm.hook_add(UC_HOOK_CODE, collect, begin=dispatch, end=dispatch)
    try:
        for index in range(36):
            put(analogue + index * 28, 0, 4095, 0, 1, -999, 0, 0)
        for block in range(6):
            arm.mem_write(report, bytes(raw_calibration[block * 32:(block + 1) * 32]))
            archive.call(0x169D68, accessory, 0xD0 + block, report, 32)
        archive.call(0x169FBE, accessory)
        assert [get(analogue + index * 28, 2) for index in (1, 2)] == list(bounds)
        arm.mem_write(report, bytes(98))
        previous = [None, None]
        packets = 0
        for raw in range(4096):
            changed.clear()
            expected = []
            for side, (lower, upper) in enumerate(bounds):
                count = raw if side == 0 else 4095 - raw
                arm.mem_write(report + 28 + 2 * side, pack("<H", count))
                lower, upper = lower + 16, upper - 16
                position = float_word((min(upper, max(lower, count)) - lower) / (upper - lower))
                if position != previous[side]:
                    expected.append((side, position))
                previous[side] = position
            archive.call(0x169D68, accessory, 1, report, 98)
            assert changed == expected, (raw, changed, expected)
            for side, position in changed:
                put(field, position)
                archive.call(FADERS[side], action, field)
                archive.call(0x147D86, provider, message)
                assert arm.reg_read(regs[0]) == 1 and get(message)[0] == 0x1F
                archive.call(0x32D996, message, 2, field)
                assert arm.reg_read(regs[0]) == 1 and get(field)[0] == side
                archive.call(0x32DA30, message, 0x6A, field)
                assert arm.reg_read(regs[0]) == 1 and get(field)[0] == float_word(-(2 * as_float(position) - 1)), (
                    raw, side, as_float(position), hex(get(field)[0])
                )
                packets += 1
            assert get(provider + 0xC)[0] == get(provider + 0x10)[0]
        print(f"8,192 raw tempo fader positions passed. Verified {packets} signed tempo messages.")
    finally:
        arm.hook_del(hook)


if __name__ == "__main__":
    if "--hotcue" in sys.argv[2:]:
        hotcue_replay(FADERS, (0.25, 0.5006, 0.75))
    else:
        archive = ArchiveStretch(b"")
        try:
            replay(archive)
        finally:
            archive.accelerate.close()
