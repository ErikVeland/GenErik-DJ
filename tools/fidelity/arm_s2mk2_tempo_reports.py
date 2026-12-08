"""Replay calibrated S2 MK2 input reports through TDJ1's tempo fader mapping."""

import json
from struct import pack

from arm_hotcue_launch import arm, get, put, regs
from arm_hotcue_controller_clock import BRIDGE_POINTER
from arm_scratch_release_cache import increment
from compare_key_lock import ArchiveStretch, word_float


def replay(archive):
    allocate = archive.allocate
    accessory, analogue, values, report, sink, callbacks = (allocate(0x300) for _ in range(6))
    queue, message, field = allocate(0xCC00), allocate(0xCC), allocate(4)
    provider = get(BRIDGE_POINTER)[0]
    archive.imports[0x5D03DC] = increment
    put(accessory + 0x38, sink)
    put(accessory + 0x5C, analogue, analogue + 3 * 28)
    put(sink, 0x79F578)
    put(sink + 0x2C, values)
    put(sink + 0x5C, callbacks)
    for index, table in enumerate((0x79FAF4, 0x79FB34), start=1):
        action = allocate(8)
        put(callbacks + index * 24 + 16, action)
        put(action, table, 0)
    put(provider + 8, queue, 0, 0)

    arm.mem_write(accessory + 0x8C, bytes([255]) * 128)
    for index in range(3):
        put(analogue + index * 28, 0, 4095, 0, 1, 16, 0)
    bounds = ((200, 3800), (300, 3700))
    arm.mem_write(accessory + 0xF8, pack("<4H", *bounds[0], *bounds[1]))
    archive.call(0x16934A, accessory)
    assert [get(analogue + 28 * index, 2) for index in (1, 2)] == list(bounds)

    cases = []
    for a, b in ((0, 0), (216, 316), (2000, 2000), (2001, 2001), (2002, 2002), (2000, 2000),
                 (3790, 3690), (4095, 4095), (1200, 2500), (500, 3200), (3550, 420), (2000, 2000)):
        arm.mem_write(report, bytes(66))
        arm.mem_write(report + 22, pack("<2H", a, b))
        archive.call(0x1691C8, accessory, 1, report, 66)
        assert arm.reg_read(regs[0]) == 1
        commands = {}
        while get(provider + 0xC)[0] != get(provider + 0x10)[0]:
            archive.call(0x147D86, provider, message)
            assert arm.reg_read(regs[0]) == 1 and get(message)[0] == 0x1F
            archive.call(0x32D996, message, 2, field)
            assert arm.reg_read(regs[0]) == 1
            side = get(field)[0]
            archive.call(0x32DA30, message, 0x6A, field)
            assert arm.reg_read(regs[0]) == 1
            commands[side] = word_float(get(field)[0])
        for side, raw in enumerate((a, b)):
            minimum, maximum = bounds[side][0] + 16, bounds[side][1] - 16
            expected = (min(maximum, max(minimum, raw)) - minimum) / (maximum - minimum)
            assert abs(word_float(get(values + 4 + side * 4)[0]) - expected) < 1e-7
            if side in commands:
                assert abs(commands[side] - (1 - 2 * expected)) < 2e-7
        cases.append({"raw": [a, b], "commands": commands})
    return {"calibration_bounds": bounds, "cases": cases}


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        print(json.dumps(replay(archive), indent=2))
    finally:
        archive.accelerate.close()
