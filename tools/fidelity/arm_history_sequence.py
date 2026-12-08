"""Exercise the TDJ1 history gate with repeated updates, a pause and a replacement load."""
from hashlib import sha256
from pathlib import Path
from struct import pack, unpack
import sys

from unicorn import Uc, UC_ARCH_ARM, UC_HOOK_CODE, UC_MODE_THUMB
from unicorn.arm_const import (
    UC_ARM_REG_C1_C0_2, UC_ARM_REG_FPEXC, UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP,
    UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2,
)

archive = Path(sys.argv[1]).read_bytes()
if sha256(archive).hexdigest() != "9d4f0e78c58bc2bff472c2fcf0e7433d9c0d72c950b4b6ff55dec98ae69d2fa7":
    raise SystemExit("Use the TDJ1 1.6.8.67 ARMv7 executable.")

arm = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
for page in (0x225000, 0x3A1000, 0x5D1000):
    arm.mem_map(page, 0x1000)
    arm.mem_write(page, archive[page:page + 0x1000])
session, stop, stack = 0x900000, 0x901000, 0x902000
arm.mem_map(session, 0x4000)
arm.reg_write(UC_ARM_REG_C1_C0_2, 0xF00000)
arm.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
first, second, replacement = 101, 202, 303


def store(offset, fmt, value):
    arm.mem_write(session + offset, pack("<" + fmt, value))


def fetch(offset, fmt):
    return unpack("<" + fmt, arm.mem_read(session + offset, len(pack("<" + fmt, 0))))[0]


def call(address, *values):
    for index, value in enumerate(values):
        arm.reg_write(UC_ARM_REG_R0 + index, value)
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_LR, stop | 1)
    arm.emu_start(address | 1, stop, count=500)
    assert arm.reg_read(UC_ARM_REG_PC) == stop


def ticks(count, cross, deck=0):
    store(0x5C, "f", cross)
    for index in range(count):
        call(0x22520C, session, deck, 100_000 + index)


def partners():
    return fetch(0x2C, "Q"), fetch(0x48, "Q")


def update_count():
    return fetch(0x60, "I")


if sys.argv[2:] == ["--timer-overlap"]:
    store(0x18, "Q", first)
    store(0x34, "Q", second)
    call(0x2251FE, session, 1)
    ticks(600, 0)
    assert update_count() == 600 and partners() == (0, 0)
    ticks(600, 0)
    assert update_count() == 1200 and partners() == (0, 0)
    ticks(1, 0)
    assert update_count() == 1201 and partners() == (second, first)
    print("Centred update counts before and at the paired-ID write: 600/1200/1201.")
    raise SystemExit

store(0x18, "Q", first)
store(0x34, "Q", second)
call(0x2251FE, session, 1)
ticks(600, 0)
ticks(40, 0.5)
assert update_count() == 600 and partners() == (0, 0)
ticks(600, -0.499)
ticks(20, 0, deck=1)
assert update_count() == 1200 and partners() == (0, 0)
ticks(1, 0)
assert update_count() == 1201 and partners() == (second, first)
print("Off-centre updates preserve progress, and deck B updates do not advance the gate. Update 1,201 writes both partner IDs.")

call(0x2251FE, session, 0)
assert update_count() == 0 and partners() == (second, first)
call(0x2251FE, session, 1)
ticks(100, 0)
assert update_count() == 100

# Supply the archived ID conversion at the string boundary. The original routine keeps the
# outgoing row and clears the overlap count when it registers a replacement.
history = session + 0x3000
store(0, "I", history)
store(4, "I", history)
store(8, "I", history + 0x200)


def id_bridge(cpu, address, _size, _state):
    if address == 0x3A1FB8:
        cpu.reg_write(UC_ARM_REG_R0, session + 0x100)
    else:
        cpu.reg_write(UC_ARM_REG_R0, replacement)
        cpu.reg_write(UC_ARM_REG_R1, 0)
    cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))


arm.hook_add(UC_HOOK_CODE, id_bridge, begin=0x3A1FB8, end=0x3A1FB8)
arm.hook_add(UC_HOOK_CODE, id_bridge, begin=0x5D172C, end=0x5D172C)
call(0x225132, session, session + 0x100, 100_100, 1)
assert fetch(0x34, "Q") == replacement and update_count() == 0
assert fetch(4, "I") == history + 0x1C
old_id, = unpack("<Q", arm.mem_read(history, 8))
old_partner, = unpack("<Q", arm.mem_read(history + 0x14, 8))
assert (old_id, old_partner) == (second, first)
ticks(1201, 0)
assert partners() == (replacement, first)
print("Pause resets the counter. A replacement archives the outgoing partner row, clears the counter and learns the new partner.")
