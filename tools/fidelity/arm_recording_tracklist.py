"""Replay the TDJ1 tracklist duration and time conversion branches."""

from hashlib import sha256
from pathlib import Path
from struct import pack, unpack
import sys

from unicorn import UC_ARCH_ARM, UC_HOOK_CODE, UC_MODE_THUMB, Uc
from unicorn.arm_const import (
    UC_ARM_REG_IP, UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R0, UC_ARM_REG_R1,
    UC_ARM_REG_R2, UC_ARM_REG_R3, UC_ARM_REG_R5, UC_ARM_REG_R8, UC_ARM_REG_SP,
)

archive = Path(sys.argv[1]).read_bytes()
if sha256(archive).hexdigest() != "9d4f0e78c58bc2bff472c2fcf0e7433d9c0d72c950b4b6ff55dec98ae69d2fa7":
    raise SystemExit("Use the TDJ1 1.6.8.67 ARMv7 executable.")
arm = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
arm.mem_map(0x200000, 0x10000)
arm.mem_write(0x200000, archive[0x200000:0x210000])
arm.mem_map(0x5D0000, 0x1000)
arm.mem_map(0x900000, 0x8000)
recorder, entry, entries, stack = 0x900000, 0x901000, 0x902000, 0x906000
arm.mem_write(recorder + 0xC, pack("<I", entries))
arm.mem_write(entries, pack("<I", entry))


def clock_and_qualification(frame, active, previous, start, qualified):
    arm.mem_write(entry + 0x3C, pack("<QQBB", start, 0, qualified, previous))
    arm.mem_write(stack + 0xC, pack("<Q", frame))
    for register, value in ((UC_ARM_REG_SP, stack), (UC_ARM_REG_R8, recorder),
                            (UC_ARM_REG_R1, 0), (UC_ARM_REG_R2, entry), (UC_ARM_REG_IP, active)):
        arm.reg_write(register, value)
    arm.emu_start(0x20CD91, 0x20CE04, count=100)
    start, last, qualified, active = unpack("<QQBB", arm.mem_read(entry + 0x3C, 18))
    assert last == frame
    return start, bool(qualified), bool(active)


cases = (
    (220_499, True, True, 0, False, (0, False, True)),
    (220_500, True, True, 0, False, (0, False, True)),
    (220_501, True, True, 0, False, (0, True, True)),
    (220_501, False, True, 0, False, (0, False, False)),
    (221_000, True, False, 0, False, (221_000, False, True)),
    (440_000, False, True, 0, True, (0, True, False)),
    (441_000, True, False, 0, True, (0, True, True)),
    ((1 << 32) + 120_501, True, True, (1 << 32) - 100_000, False,
     ((1 << 32) - 100_000, True, True)),
)
for frame, active, previous, start, qualified, expected in cases:
    result = clock_and_qualification(frame, active, previous, start, qualified)
    assert result == expected, (frame, active, previous, start, qualified, result, expected)
    print(f"Eligibility frame={frame} active={active} previous={previous} start={start} qualified={qualified}: {result}")


def division(cpu, _address, _size, _data):
    lo, hi, divisor, divisor_hi = (cpu.reg_read(r) for r in (
        UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3))
    assert divisor == 44_100 and divisor_hi == 0
    ticks = unpack("<q", pack("<II", lo, hi))[0]
    magnitude = abs(ticks) // divisor
    quotient = (-magnitude if ticks < 0 else magnitude) & ((1 << 64) - 1)
    cpu.reg_write(UC_ARM_REG_R0, quotient & 0xFFFFFFFF)
    cpu.reg_write(UC_ARM_REG_R1, quotient >> 32)
    cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))


arm.hook_add(UC_HOOK_CODE, division, begin=0x5D04CC, end=0x5D04CC)
origin = (1 << 32) - 1000
arm.mem_write(recorder, pack("<Q", origin))
for elapsed, expected in ((0, 0), (44_099, 0), (44_100, 1), (44_101, 1), (220_501, 5)):
    arm.mem_write(entry + 0x3C, pack("<Q", origin + elapsed))
    arm.reg_write(UC_ARM_REG_R8, recorder)
    arm.reg_write(UC_ARM_REG_R5, entry)
    arm.emu_start(0x20CECF, 0x20CEEC, count=30)
    seconds = unpack("<i", arm.mem_read(entry + 0x20, 4))[0]
    assert seconds == expected, (elapsed, seconds, expected)
    print(f"Timestamp elapsed={elapsed}: {seconds}")
