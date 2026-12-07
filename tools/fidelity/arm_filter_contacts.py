"""Replay the original XY pad's contact order and axis output."""

from hashlib import sha256
from itertools import count
from pathlib import Path
from struct import pack, unpack
import sys

from unicorn import UC_ARCH_ARM, UC_HOOK_CODE, UC_MODE_THUMB, Uc
from unicorn.arm_const import (
    UC_ARM_REG_C1_C0_2, UC_ARM_REG_FPEXC, UC_ARM_REG_LR, UC_ARM_REG_PC,
    UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3, UC_ARM_REG_SP,
)

archive = Path(sys.argv[1]).read_bytes()
if sha256(archive).hexdigest() != "9d4f0e78c58bc2bff472c2fcf0e7433d9c0d72c950b4b6ff55dec98ae69d2fa7":
    raise SystemExit("Use the TDJ1 1.6.8.67 ARMv7 executable.")

arm = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
arm.mem_map(0x4000, 0x7FC000)
arm.mem_write(0x4000, archive[0x4000:0x800000])
arm.mem_map(0x900000, 0x6000)
arm.reg_write(UC_ARM_REG_C1_C0_2, 0xF00000)
arm.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
pad, contacts, point, stack, sentinel = range(0x900000, 0x905000, 0x1000)
heap = count(0x905000, 0x20)
arm.mem_write(pad, pack("<I", 0x7B4C5C))
arm.mem_write(pad + 0x158, pack("<III", contacts, contacts, contacts + 16))
arm.mem_write(pad + 0x100, pack("<ffff", 40, 80, 160, 120))
updates = []


def bridge(cpu, address, _size, _data):
    if address == 0x5D01EC:
        cpu.reg_write(UC_ARM_REG_R0, next(heap))
    elif address in (0x3A4F70, 0x3C59BC):
        cpu.reg_write(UC_ARM_REG_R0, 0)
        cpu.reg_write(UC_ARM_REG_R1, 0)
    elif address == 0x5D0F8C:
        target, source, size = (cpu.reg_read(reg) for reg in (UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2))
        cpu.mem_write(target, bytes(cpu.mem_read(source, size)))
    elif address == 0x3C5AB8:
        x, y = unpack("<ff", cpu.mem_read(pad + 0xE8, 8))
        first, end = unpack("<II", cpu.mem_read(pad + 0x158, 8))
        updates.append((x, y, first == end))
    elif address not in (0x99D10, 0x5D01CC):
        return
    cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))


def event(address, identity, x, y):
    arm.mem_write(point, pack("<ff", x, y))
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
    for register, value in zip(
        (UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3), (pad, point, identity, 0)
    ):
        arm.reg_write(register, value)
    arm.emu_start(address | 1, sentinel, count=500)
    assert arm.reg_read(UC_ARM_REG_PC) == sentinel


arm.hook_add(UC_HOOK_CODE, bridge)
down, move, up = (0x3C5876, 0x3C5C38, 0x3C5D5C)
event(down, 1, 80, 110)
event(down, 2, 160, 170)
event(move, 1, 120, 140)
event(move, 2, 280, -20)
event(up, 2, 280, -20)
event(up, 1, 120, 140)
assert updates == [
    (0.25, 0.25, False), (0.75, 0.75, False), (1.0, 0.0, False),
    (0.5, 0.5, False), (0.5, 0.5, True),
], updates
print("Newest contact drives both axes. Lifting it restores the survivor. The final lift ends the gesture.")

updates.clear()
event(down, 3, 80, 110)
event(down, 4, 160, 170)
event(up, 3, 80, 110)
event(up, 4, 160, 170)
assert updates == [
    (0.25, 0.25, False), (0.75, 0.75, False), (0.75, 0.75, False), (0.75, 0.75, True),
], updates
print("Lifting the older contact preserves the newer contact's coordinates.")
