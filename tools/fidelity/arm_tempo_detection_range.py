"""Replay the archived tempo range preference and the fallback tempo fold."""

from hashlib import sha256
from itertools import product
from math import isclose
from pathlib import Path
from struct import pack, unpack
import sys

from unicorn import UC_ARCH_ARM, UC_MODE_THUMB, Uc
from unicorn.arm_const import (
    UC_ARM_REG_C1_C0_2, UC_ARM_REG_FPEXC, UC_ARM_REG_R1, UC_ARM_REG_R2,
    UC_ARM_REG_R10, UC_ARM_REG_S0, UC_ARM_REG_SP,
)

archive = Path(sys.argv[1]).read_bytes()
if sha256(archive).hexdigest() != "9d4f0e78c58bc2bff472c2fcf0e7433d9c0d72c950b4b6ff55dec98ae69d2fa7":
    raise SystemExit("Use the TDJ1 1.6.8.67 ARMv7 executable.")
arm = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
arm.mem_map(0, 0x800000)
arm.mem_write(0x4000, archive[0x4000:0x800000])
arm.mem_map(0x900000, 0x6000)
arm.reg_write(UC_ARM_REG_C1_C0_2, 0xF00000)
arm.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
stack, session, song_library, range_fields, result = (0x900000, 0x901000, 0x902000, 0x903000, 0x904000)
arm.reg_write(UC_ARM_REG_SP, stack)
arm.mem_write(session + 0x838, pack("<I", song_library))
arm.mem_write(stack + 0x1C, pack("<I", session))
arm.mem_write(stack + 0x2C, pack("<I", session))


def read_range(selection, *, startup):
    selection_offset = 0x14 if startup else 0x550
    arm.mem_write(stack + selection_offset, pack("<I", selection))
    start, stop = (0x3A58E, 0x3A5CE) if startup else (0x56468, 0x564BC)
    arm.emu_start(start | 1, stop, count=100)
    return unpack("<ff", arm.mem_read(song_library + 0xDC, 8))


def fold_in_original(tempo, low, high):
    arm.mem_write(range_fields, pack("<ff", low, high))
    arm.mem_write(stack + 0x18, pack("<I", result))
    arm.reg_write(UC_ARM_REG_R10, range_fields)
    period, = unpack("<I", pack("<f", 60 / tempo))
    arm.reg_write(UC_ARM_REG_S0, period)
    arm.emu_start(0x33CA5F, 0x33CAB8, count=200)
    return unpack("<f", arm.mem_read(result, 4))[0]


arm.emu_start(0x3A54F, 0x3A552, count=2)
default = arm.reg_read(UC_ARM_REG_R2)
assert default == 12068
assert read_range(default, startup=True) == (68, 135)
print("Default automatic tempo detection range: 68–135 BPM")

for low in (50, 68, 90, 110):
    upper = 2 * low - 1
    for startup in (False, True):
        assert read_range(12000 + low, startup=startup) == (low, upper)
    print(f"Startup and picker write {low}–{upper} BPM")

fold_cases = [(low, tempo) for low, tempo in product((50, 68, 90, 110), (30, 50, 61, 72, 80, 96, 120, 160, 219, 320))]
fold_cases.extend((low, tempo) for low in (50, 68, 90, 110) for tempo in (low, 2 * low - 1, 2 * low - 0.5))
for low, tempo in fold_cases:
    upper = 2 * low - 1
    period, = unpack("<f", pack("<f", 60 / tempo))
    expected, = unpack("<f", pack("<f", 60 / period))
    if expected > upper:
        while expected > upper:
            expected *= 0.5
    else:
        while expected < low:
            expected *= 2
    actual = fold_in_original(tempo, low, upper)
    assert isclose(actual, expected, abs_tol=0.0001), (tempo, low, upper, actual, expected)
print(f"{len(fold_cases)} fallback tempo fold cases passed")
print(f"Fallback 160 BPM with the default range: {fold_in_original(160, 68, 135):g} BPM")
