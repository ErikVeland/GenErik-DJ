"""Replay TDJ1's display timing and its main scene update dispatch."""

from hashlib import sha256
from pathlib import Path
from struct import pack, unpack
import sys

from unicorn import UC_ARCH_ARM, UC_HOOK_CODE, UC_MODE_THUMB, Uc
from unicorn.arm_const import (
    UC_ARM_REG_C1_C0_2, UC_ARM_REG_FPEXC, UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP,
    UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3,
    UC_ARM_REG_R4, UC_ARM_REG_R5, UC_ARM_REG_R6,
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
controller, platform, manager, children, scene, stack = range(0x900000, 0x906000, 0x1000)


def write(address, *values):
    arm.mem_write(address, pack("<" + "I" * len(values), *values))


def read(address):
    return unpack("<I", arm.mem_read(address, 4))[0]


def run(start, stop):
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.emu_start(start | 1, stop, count=300)
    assert arm.reg_read(UC_ARM_REG_PC) == stop


# Supply the platform classification where the loader resolves the global pointer.
write(0x798098, platform)
write(stack + 0x10C, controller)
write(controller + 12, 0x901100)
intervals = (1, 3, 2, 1, 1, 3, 1, 1, 1)
for device_class, expected in enumerate(intervals):
    write(platform, device_class)
    run(0x195A2, 0x195EC)
    interval = read(controller + 8)
    assert interval == expected, (device_class, interval)

    arm.reg_write(UC_ARM_REG_R6, controller)
    arm.reg_write(UC_ARM_REG_R4, 12)
    arm.reg_write(UC_ARM_REG_R5, 0)
    run(0x1DEB2, 0x1DED0)
    assert arm.reg_read(UC_ARM_REG_R0) == 0x901100
    assert arm.reg_read(UC_ARM_REG_R1) == 0x5F055B
    assert arm.reg_read(UC_ARM_REG_R2) == interval

    run(0x1DF32, 0x1DF90)
    delay, = unpack("<d", pack("<II", arm.reg_read(UC_ARM_REG_R2), arm.reg_read(UC_ARM_REG_R3)))
    assert delay == interval * (1 / 60)
    print(f"Platform class {device_class}: display interval {interval}, timer interval {delay:.8f} seconds")

# Use the archived UIHostFrame vtable and stop before its update body.
write(manager + 4, children, children + 4)
write(children, scene)
write(scene, 0x79B7A4)
arm.reg_write(UC_ARM_REG_R0, manager)
arm.reg_write(UC_ARM_REG_R1, 0)


def skip_scene_maintenance(cpu, _address, _size, _data):
    cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))


arm.hook_add(UC_HOOK_CODE, skip_scene_maintenance, begin=0x3AEA94, end=0x3AEA94)
run(0x3B305C, 0xA035C)
assert arm.reg_read(UC_ARM_REG_R0) == scene
print("The engine update dispatch reaches UIHostFrame::update.")
