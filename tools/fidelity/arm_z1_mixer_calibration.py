"""Replay calibration replies and analogue reports from the original iPad Z1."""
from struct import pack, pack_into
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, get, put, regs
from compare_key_lock import ArchiveStretch, float_word

LINEAR = (0, 5, 11, 12, 13)
DEFAULT = (16, 2048, 4080)
POSITIONS = [(300 + i * 11, 1800 + i * 13, 3600 + i * 7) for i in range(14)]


def expected(raw, bounds, linear):
    minimum, centre, maximum = bounds
    lo, hi = minimum + 16, maximum - 16
    raw = max(lo, min(hi, raw))
    if linear:
        return float_word((raw - lo) / (hi - lo))
    if raw < centre - 32:
        return float_word((raw - lo) / (2 * (centre - 32 - lo)))
    if raw > centre + 32:
        offset = (raw - centre - 32) / (2 * (hi - centre - 32))
        return float_word(0.5 + offset)
    return float_word(0.5)


def replay(archive):
    accessory, analogue, report, sink, vtable, dispatch = (archive.allocate(0x400) for _ in range(6))
    put(accessory + 0x38, sink)
    put(accessory + 0x5C, analogue, analogue + 14 * 28)
    put(sink, vtable)
    put(vtable + 0x10, dispatch | 1)
    requests, updates = [], {}

    def capture(cpu, address, _size, _context):
        _, index, value = (cpu.reg_read(register) for register in regs[:3])
        if address == dispatch:
            assert index not in updates
            updates[index] = value
        else:
            requests.append(index)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hooks = [
        arm.hook_add(UC_HOOK_CODE, capture, begin=address, end=address)
        for address in (0x16BBC4, dispatch)
    ]
    try:
        reports = 0
        for missing in (False, True):
            settings = [DEFAULT if missing and index % 2 else triple for index, triple in enumerate(POSITIONS)]
            calibration = bytearray([255] * 96)
            for index, (minimum, centre, maximum) in enumerate(settings):
                put(analogue + index * 28, 16, 4080, 2048, int(index in LINEAR), -999, 0, 0)
                if missing and index % 2:
                    continue
                offset = 18 + index * 6 if index < 11 else 84 + (index - 11) * 4
                if index < 11:
                    pack_into("<HHH", calibration, offset, minimum, centre, maximum)
                else:
                    pack_into("<HH", calibration, offset, minimum, maximum)
            arm.mem_write(accessory + 0x40, b"\xd0\x01")
            requests.clear()
            for block in range(3):
                arm.mem_write(report, bytes(calibration[32 * block:32 * (block + 1)]))
                archive.call(0x16AC24, accessory, 0xD0 + block, report, 32)
                assert arm.reg_read(regs[0]) == 1
            assert requests == [0xD1, 0xD2, 1], requests
            previous = [None] * 14
            for step in range(4096):
                values = [step if index % 2 == 0 else 4095 - step for index in range(14)]
                arm.mem_write(report, pack("<14HB", *values, 0))
                updates.clear()
                archive.call(0x16AC24, accessory, 1, report, 29)
                assert arm.reg_read(regs[0]) == 1
                changed = set()
                for index, raw in enumerate(values):
                    _, _, _, _, _, value, _ = get(analogue + index * 28, 7)
                    target = expected(raw, settings[index], index in LINEAR)
                    assert abs(value - target) <= 1, (missing, index, raw, hex(value), hex(target))
                    if target != previous[index]:
                        changed.add(index)
                    previous[index] = target
                assert updates.keys() == changed, (missing, step, updates.keys(), changed)
                reports += 1
        print(f"{reports:,} Z1 reports passed across {reports * 14:,} analogue positions.")
    finally:
        for hook in hooks:
            arm.hook_del(hook)


if __name__ == "__main__":
    ref = ArchiveStretch(b"")
    try:
        replay(ref)
    finally:
        ref.accelerate.close()
