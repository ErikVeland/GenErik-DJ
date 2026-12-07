"""Replay the TDJ1 ordinary Hotcue output message through preview voice setup."""

from hashlib import sha256
from itertools import product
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
arm.reg_write(UC_ARM_REG_C1_C0_2, 0xF00000)
arm.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
arm.mem_map(0x4000, 0x7FC000)
arm.mem_write(0x4000, archive[0x4000:0x800000])
arm.mem_map(0x1000000, 0x10000)
root, deck, peer, message, entries, voices, voice = range(0x1000000, 0x1007000, 0x1000)
stack, sentinel = 0x100C000, 0x100E000
beat = 4096
regs = (UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3)


def put(address, *values):
    arm.mem_write(address, pack("<" + "I" * len(values), *(x & 0xFFFFFFFF for x in values)))


def get(address, count=1):
    return unpack("<" + "I" * count, arm.mem_read(address, count * 4))


def pair(low, high):
    return unpack("<q", pack("<II", low, high))[0]


def run(position, clock, quantum, synced, reference, flux, clock_quantum, grid_anchor=0):
    arm.mem_write(root, bytes(0x8000))
    put(root + 0x7F4, entries, entries + 8)
    put(root + 0x804, clock, 0)
    put(root + 0x858, clock_quantum, 0)
    put(entries, entries + 16, entries + 32)
    put(entries + 16, deck)
    put(entries + 32, peer)
    put(deck, deck + 0x200)
    put(peer, deck + 0x200)
    put(deck + 0x20C, 0x7F0001)
    put(deck + 8, 1, 1)
    put(peer + 8, 2, 2)
    put(deck + 0x30, voices, voices + 4)
    put(voices, voice)
    arm.mem_write(deck + 0x14, bytes((synced, 0, flux)))
    sent_quantum = (beat if quantum == 4 * beat else quantum) / beat
    if not synced:
        sent_quantum = 0
    voice_calls = []

    def bridge(cpu, address, _size, _data):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x512C4:
            # Supply readable memory for the host stack guard.
            cpu.reg_write(UC_ARM_REG_R0, root)
            return
        if address == 0x32D72E:
            # Feed the fields from arm_hotcue_recall.py into the launch decoder.
            cpu.reg_write(UC_ARM_REG_R0, 0xA3)
        elif address == 0x32DD32:
            put(r1, 1)
            cpu.reg_write(UC_ARM_REG_R0, 1)
        elif address == 0x32DC90:
            assert r1 == 0x19
            put(r2, position, 0)
            cpu.reg_write(UC_ARM_REG_R0, 1)
        elif address == 0x32DBF6:
            flags = {0x2C: 1, 0x37: 1, 0x2F: 1, 0x24: int(flux)}
            if r1 in flags:
                cpu.mem_write(r2, bytes((flags[r1],)))
            cpu.reg_write(UC_ARM_REG_R0, int(r1 in flags))
        elif address == 0x32DA30:
            assert r1 in (0x1B, 0x22)
            cpu.mem_write(r2, pack("<f", sent_quantum if r1 == 0x1B else 0))
            cpu.reg_write(UC_ARM_REG_R0, 1)
        elif address == 0x5D050C:
            value = int(unpack("<d", pack("<II", r0, r1))[0])
            cpu.reg_write(UC_ARM_REG_R0, value & 0xFFFFFFFF)
            cpu.reg_write(UC_ARM_REG_R1, value >> 32)
        elif address == 0x5D04CC:
            number, divisor = pair(r0, r1), pair(r2, r3)
            quotient = abs(number) // divisor * (-1 if number < 0 else 1)
            cpu.reg_write(UC_ARM_REG_R0, quotient & 0xFFFFFFFF)
            cpu.reg_write(UC_ARM_REG_R1, (quotient >> 32) & 0xFFFFFFFF)
        elif address == 0x7F0000:
            cpu.reg_write(UC_ARM_REG_R0, int(reference and r0 == peer))
        elif address == 0x40A58:
            cpu.reg_write(UC_ARM_REG_R0, int(reference and get(r1) == (2,)))
        elif address == 0x43C5C:
            cpu.reg_write(UC_ARM_REG_R0, 0)
        elif address in (0x176C00, 0x176368):
            shift = grid_anchor if address == 0x176368 else -grid_anchor
            projected = pair(r2, r3) + shift
            put(r0, projected, projected >> 32)
        elif address == 0x173830:
            cpu.reg_write(UC_ARM_REG_R0, 0)
        elif address == 0x4CDD0:
            put(r1, clock, 0)
        elif address == 0x1791E0:
            # Record the requested clock and source coordinates at the audio voice boundary.
            assert r0 == voice
            voice_calls.append((pair(r2, r3), pair(*get(cpu.reg_read(UC_ARM_REG_SP), 2))))
        elif address == 0x180F72:
            cpu.emu_stop()
            return
        elif address not in (0x5D045C, 0x182A30):
            return
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    hook = arm.hook_add(UC_HOOK_CODE, bridge)
    try:
        arm.reg_write(UC_ARM_REG_SP, stack)
        arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
        arm.reg_write(UC_ARM_REG_R0, root)
        arm.reg_write(UC_ARM_REG_R1, message)
        arm.emu_start(0x51291, sentinel, count=4000)
        assert arm.reg_read(UC_ARM_REG_PC) == 0x180F72, hex(arm.reg_read(UC_ARM_REG_PC))
        assert arm.mem_read(deck + 0xC2, 1) == b"\x01"
        assert arm.mem_read(deck + 0xBC, 1) == b"\x00"
        assert len(voice_calls) == 1, voice_calls
        return voice_calls[0]
    finally:
        arm.hook_del(hook)


if __name__ == "__main__":
    sizes = (beat // 4, beat // 2, beat, 4 * beat)
    offsets = (0, 1, 512, 1023, 1024, 2048, 2300, 4095)
    clocks = (0, 1, 1023, 1024, 2047, 4095)
    count = 0
    for active, sync, flux, quantum, clock_quantum, offset, phase in product(
        (False, True), (False, True), (False, True), sizes, (0, *sizes), offsets, clocks,
    ):
        cue, clock = beat * 17 + offset, beat * 23 + phase
        source_step = min(beat, quantum)
        expected_clock, expected_source = clock, cue
        if active and sync:
            expected_source = ((cue + source_step // 2) // source_step) * source_step
            if clock_quantum:
                cue_phase = expected_source % clock_quantum if clock_quantum == 4 * beat else 0
                expected_clock = ((clock - cue_phase + clock_quantum - 1) // clock_quantum) * clock_quantum + cue_phase
        actual = run(cue, clock, quantum, sync, active, flux, clock_quantum)
        assert actual == (expected_clock, expected_source), (
            active, sync, flux, quantum, clock_quantum, offset, phase,
            actual, (expected_clock, expected_source),
        )
        count += 1
    print(f"{count} stopped Hotcue clock, cue source and preview-state comparisons passed.")

    pickups = (-8192, -6144, -4097, -4096, -4095, -2048, -1536, -1024, -512, -1)
    count = 0
    for quantum, offset, pickup in product(sizes, (0, 1, 3072, 4095), pickups):
        anchor, clock = 90000, 23 * beat + offset
        step = min(beat, quantum)
        source = ((pickup + step // 2) // step) * step
        phase = source % quantum if quantum == 4 * beat else 0
        target = ((clock - phase + quantum - 1) // quantum) * quantum + phase
        actual = run(anchor + pickup, clock, quantum, True, True, False, quantum, anchor)
        assert actual == (target, source), (quantum, offset, pickup, actual, (target, source))
        count += 1
    print(f"{count} stopped Hotcue comparisons for pickups before beat one passed.")
