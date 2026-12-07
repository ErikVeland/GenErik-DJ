"""Replay TDJ1 crossfader gain, including the Sharp XFade option."""

from hashlib import sha256
from itertools import product
from pathlib import Path
from struct import pack, unpack
import sys

from unicorn import UC_ARCH_ARM, UC_MODE_THUMB, Uc
from unicorn.arm_const import (
    UC_ARM_REG_C1_C0_2, UC_ARM_REG_D8, UC_ARM_REG_D9, UC_ARM_REG_FPEXC, UC_ARM_REG_LR,
    UC_ARM_REG_PC, UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3,
    UC_ARM_REG_S0, UC_ARM_REG_SP,
)

archive = Path(sys.argv[1]).read_bytes()
if sha256(archive).hexdigest() != "9d4f0e78c58bc2bff472c2fcf0e7433d9c0d72c950b4b6ff55dec98ae69d2fa7":
    raise SystemExit("Use the TDJ1 1.6.8.67 ARMv7 executable.")

arm = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
for base in (0x3D000, 0x218000):
    arm.mem_map(base, 0x1000)
    arm.mem_write(base, archive[base:base + 0x1000])
arm.mem_map(0x900000, 0x6000)
arm.reg_write(UC_ARM_REG_C1_C0_2, 0xF00000)
arm.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
mixer, owner, stack, sentinel = (0x900000, 0x901000, 0x904000, 0x905000)
arm.mem_write(stack + 8, pack("<I", owner))
threshold, = unpack("<d", archive[0x3DE08:0x3DE10])
assert threshold == 0.02
arm.reg_write(UC_ARM_REG_D8, unpack("<Q", pack("<d", threshold))[0])
arm.reg_write(UC_ARM_REG_D9, 0)


def float_word(value):
    return unpack("<I", pack("<f", value))[0]


def as_float(word):
    return unpack("<f", pack("<I", word))[0]


def call(address, stop, *values):
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
    for register, value in zip((UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3), values):
        arm.reg_write(register, value)
    arm.emu_start(address | 1, stop, count=100)
    assert arm.reg_read(UC_ARM_REG_PC) == stop


def replay(position, deck, sharp):
    call(0x2183BC, sentinel, mixer, float_word(position), 0, 1)
    if deck is None:
        arm.reg_write(UC_ARM_REG_S0, float_word(1))
    else:
        call(0x218414, sentinel, mixer, int(deck == "A"))
        arm.reg_write(UC_ARM_REG_S0, arm.reg_read(UC_ARM_REG_R0))
    arm.mem_write(owner + 0x914, bytes([sharp]))
    call(0x3DCE8, 0x3DD06)
    return as_float(arm.reg_read(UC_ARM_REG_S0))


positions = [-1.25, 1.25] + [n / 32 for n in range(-32, 33)]
positions += [side * as_float(float_word(0.98) + step) for side in (-1, 1) for step in (-1, 0, 1)]
for position, deck, sharp in product(positions, ("A", "B", None), (False, True)):
    stored = max(-1, min(1, as_float(float_word(position))))
    expected = 1 if deck is None else as_float(float_word(min(1, 1 - stored if deck == "A" else 1 + stored)))
    if sharp:
        expected = float(expected >= threshold)
    actual = replay(position, deck, sharp)
    assert actual == expected, (position, deck, sharp, actual, expected)

print(f"{len(positions) * 6} crossfader target comparisons passed.")
print("Sharp cutoff literal:", threshold)
for position in (0.97, 0.98, 0.99):
    print(f"Signed position {position:.2f}, A gain: {replay(position, 'A', False):.8f}"
          f" (standard), {replay(position, 'A', True):.0f} (sharp)")
