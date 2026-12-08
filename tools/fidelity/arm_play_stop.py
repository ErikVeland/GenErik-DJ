"""Exercise the normal TDJ1 Stop routine with supplied voice counters."""

from itertools import product
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import (
    UC_ARM_REG_C1_C0_2, UC_ARM_REG_FPEXC, UC_ARM_REG_LR, UC_ARM_REG_PC,
    UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3,
)

from arm_stripe import beat, clock, deck, get64, prepare, put32, put64, sentinel, uc


def call(address, stop, *values):
    for register, value in zip((UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3), values):
        uc.reg_write(register, value)
    uc.reg_write(UC_ARM_REG_LR, sentinel | 1)
    uc.emu_start(address | 1, stop, count=1500)
    assert uc.reg_read(UC_ARM_REG_PC) == stop


def bridge(cpu, address, _size, _state):
    words = pack("<II", cpu.reg_read(UC_ARM_REG_R0), cpu.reg_read(UC_ARM_REG_R1))
    if address == 0x5D054C:
        lo, hi = unpack("<II", pack("<d", float(unpack("<q", words)[0])))
    elif address == 0x5D050C:
        value = unpack("<d", words)[0]
        lo, hi = unpack("<II", pack("<q", int(value)))
    elif address == 0x5D055C:
        lo, = unpack("<I", pack("<f", float(unpack("<q", words)[0])))
        hi = 0
    elif address in (0x179524, 0x18E3B0, 0x17B118):
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
        return
    else:
        return
    cpu.reg_write(UC_ARM_REG_R0, lo)
    cpu.reg_write(UC_ARM_REG_R1, hi)
    cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))


def stop_case(synced, active, samples, grid_bpm):
    prepare(synced)
    voice, media, render = 0x1014000, 0x1014400, 0x1018000
    uc.mem_write(voice, bytes(0x800))
    uc.mem_write(render, bytes(0x4000))
    put32(deck, 0x7A2B70)
    put32(deck + 0x30, media + 0x100)
    put32(deck + 0x34, media + 0x104)
    put32(media + 0x100, voice)
    put64(deck + 0x3C, beat // 2)
    put64(deck + 0x44, 2_500_000)
    uc.mem_write(deck + 0xBC, bytes([active]))
    uc.mem_write(deck + 0xC1, bytes([active, 0, 0]))
    uc.mem_write(voice + 0x4C, bytes([active]))
    put64(voice + 0x34, 500_000_000)
    put64(voice + 0x50, 100 * beat)
    put64(voice + 0x148, -0x400000)
    put32(voice + 0x1C4, media)
    put32(voice + 0x1C8, render)
    uc.mem_write(voice + 0xC4, pack("<f", grid_bpm))
    put64(render + 0x1C18, samples)
    put64(render + 0x3C18, samples)
    uc.mem_write(clock + 0x10, pack("<f", 120.0))

    call(0x1806EC, sentinel, deck)
    assert uc.mem_read(deck + 0xC3, 1) == b"\x01"
    call(0x181928, 0x17DC78, deck, clock, 0, 0)
    assert uc.mem_read(deck + 0xBC, 1) == b"\x00"
    assert uc.mem_read(deck + 0xC1, 3) == bytes(3)
    assert uc.mem_read(voice + 0x4C, 1) == b"\x00"
    assert uc.mem_read(deck + 0x14, 1) == bytes([synced])
    return get64(deck + 0x3C), get64(deck + 0x44)


uc.reg_write(UC_ARM_REG_C1_C0_2, 0xF00000)
uc.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
uc.hook_add(UC_HOOK_CODE, bridge)
if __name__ == "__main__":
    samples = (1, 7, 22_049, 22_050, 22_051, 44_100, 44_101, 88_200, 110_250, 123_456)
    for synced, active, sample, grid_bpm in product((False, True), (False, True), samples, (0.0, 120.0, 128.0)):
        actual = stop_case(synced, active, sample, grid_bpm)
        bpm = grid_bpm or 120
        ticks = 10_000_000 * sample // 44_100
        projected_beat = int(ticks * beat * bpm / 600_000_000 + 0.5)
        projected_time = int(600_000_000 * projected_beat / (bpm * beat))
        expected = (projected_beat, projected_time) if active else (beat // 2, 2_500_000)
        assert actual == expected, (synced, active, sample, grid_bpm, actual, expected)
        print(f"Stop sync={synced} active={active} BPM={grid_bpm} source sample={sample}: {actual}")
