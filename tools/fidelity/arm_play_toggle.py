"""Replay the original Play command's stop branch with inactive voice state."""
from hashlib import sha256
from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import (
    UC_ARM_REG_C1_C0_2, UC_ARM_REG_FPEXC, UC_ARM_REG_LR, UC_ARM_REG_PC,
    UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3,
)

from arm_stripe import archive, clock, deck, get64, prepare, put32, put64, sentinel, uc

if sha256(archive).hexdigest() != "9d4f0e78c58bc2bff472c2fcf0e7433d9c0d72c950b4b6ff55dec98ae69d2fa7":
    raise SystemExit("Use the TDJ1 1.6.8.67 ARMv7 executable.")

root = 0x1015000
table, item = root + 0x2000, root + 0x2010


def call(address, stop, *values):
    for register, value in zip((UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3), values):
        uc.reg_write(register, value)
    uc.reg_write(UC_ARM_REG_LR, sentinel | 1)
    uc.emu_start(address | 1, stop, count=1200)
    assert uc.reg_read(UC_ARM_REG_PC) == stop, hex(uc.reg_read(UC_ARM_REG_PC))


def stop_voice_bridge(cpu, address, _size, _state):
    if address in (0x179524, 0x18E3B0, 0x17B118):
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))


uc.hook_add(UC_HOOK_CODE, stop_voice_bridge)
uc.reg_write(UC_ARM_REG_C1_C0_2, 0xF00000)
uc.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
cases = 0
for synced, cue_preview, beat, ticks in product(
    (False, True), (0, 1), (-4096, -1, 0, 1, 8193), (0, 22_701_104, (1 << 32) + 1)
):
    prepare(synced)
    uc.mem_write(root, bytes(0x1000))
    put32(root + 0x7F4, table)
    put32(root + 0x7F8, table + 4)
    put32(table, item)
    put32(item, deck)
    put32(deck + 8, 7)
    put32(deck, 0x7A2B70)
    voices, voice = deck + 0x600, deck + 0x800
    put32(deck + 0x30, voices)
    put32(deck + 0x34, voices + 4)
    put32(voices, voice)
    uc.mem_write(voice, bytes(0x200))
    put64(deck + 0x3C, beat)
    put64(deck + 0x44, ticks)
    uc.mem_write(deck + 0xBC, b"\x01")
    uc.mem_write(deck + 0xC1, bytes((1, cue_preview, 0)))
    call(0x4CED8, sentinel, root, 7)
    assert uc.mem_read(deck + 0xC3, 1) == b"\x01"
    call(0x181928, 0x17DC78, deck, clock, 0, 0)
    assert (get64(deck + 0x3C), get64(deck + 0x44)) == (beat, ticks)
    assert uc.mem_read(deck + 0xC1, 3) == bytes(3)
    assert uc.mem_read(deck + 0xBC, 1) == bytes(1)
    assert uc.mem_read(deck + 0x14, 1) == bytes([synced])
    cases += 1

print(f"{cases} Play-to-Stop cases preserve the parked cue and clear transport flags.")
print("Scope: set Playing indicator and inactive voice. The renderer transition into this state remains open.")
