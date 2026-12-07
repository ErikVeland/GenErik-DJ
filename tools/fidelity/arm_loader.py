"""Replay the loader's contact and release branches with a fixed widget centre."""
import sys
from itertools import product
from pathlib import Path
from struct import pack, unpack

from unicorn import Uc, UC_ARCH_ARM, UC_MODE_THUMB, UC_HOOK_CODE
from unicorn.arm_const import (
    UC_ARM_REG_C1_C0_2, UC_ARM_REG_D16, UC_ARM_REG_FPEXC, UC_ARM_REG_R2,
    UC_ARM_REG_R4, UC_ARM_REG_R5, UC_ARM_REG_R6, UC_ARM_REG_S0, UC_ARM_REG_S16,
    UC_ARM_REG_S18, UC_ARM_REG_S20, UC_ARM_REG_SP,
)

import json

archive = Path(sys.argv[1]).read_bytes()
arm = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
arm.mem_map(0xa8000, 0x2000)
arm.mem_write(0xa8000, archive[0xa8000:0xaa000])
arm.mem_map(0x100000, 0x2000)
arm.reg_write(UC_ARM_REG_C1_C0_2, 0xf00000)
arm.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
widget, stack = 0x100000, 0x101000
arm.reg_write(UC_ARM_REG_SP, stack)


def read_integer(address):
    return unpack("<i", arm.mem_read(address, 4))[0]


def set_single(reg, value):
    arm.reg_write(reg, unpack("<I", pack("<f", value))[0])


def claim(position):
    arm.mem_write(widget + 0xec, pack("<i", -1))
    arm.mem_write(stack + 4, pack("<f", 0))
    arm.reg_write(UC_ARM_REG_R4, 1)
    arm.reg_write(UC_ARM_REG_R5, widget)
    set_single(UC_ARM_REG_S16, position)
    arm.emu_start(0xa8ddb, 0xa8df8, count=30)
    return read_integer(widget + 0xec) == 1


def stop_at_release_branch(cpu, address, _size, visited):
    if address in (0xa9032, 0xa90ee):
        visited.append(address)
        cpu.emu_stop()


release_branches = []
arm.hook_add(UC_HOOK_CODE, stop_at_release_branch, release_branches, begin=0xa9032, end=0xa90ee)


def release(position, travel):
    release_branches.clear()
    set_single(UC_ARM_REG_S20, 52 + 2 * travel)
    arm.reg_write(UC_ARM_REG_D16, unpack("<Q", pack("<ff", 52, 52))[0])
    set_single(UC_ARM_REG_S16, position)
    set_single(UC_ARM_REG_S18, 0)
    arm.emu_start(0xa9005, 0xa90f0, count=30)
    if release_branches == [0xa90ee]:
        return None
    if release_branches != [0xa9032]:
        raise RuntimeError(f"Unexpected release branch {release_branches}")
    set_single(UC_ARM_REG_S16, position)
    set_single(UC_ARM_REG_S0, 0)
    arm.reg_write(UC_ARM_REG_R6, widget)
    arm.reg_write(UC_ARM_REG_R2, 2)
    arm.emu_start(0xa905b, 0xa9074, count=20)
    return "a" if read_integer(widget + 0xf0) == 2 else "b"


vectors = []
for travel in (18, 23):
    threshold = travel - 10
    starts = (-20.25, -20, -19.75, 0, 19.75, 20, 20.25)
    ends = (-travel, -threshold - 0.25, -threshold, -threshold + 0.25,
            0, threshold - 0.25, threshold, threshold + 0.25, travel)
    vectors.extend((start, end, travel, None) for start, end in product(starts, ends))
vectors.extend((edge, edge, 18, 0.2) for edge in (-48, 48))

print(json.dumps([
    {"start": start, "end": end, "travel": travel, "edge": edge,
     "deck": release(end, travel) if claim(start) else None}
    for start, end, travel, edge in vectors
]))
