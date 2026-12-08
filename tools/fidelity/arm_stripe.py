from itertools import product
from pathlib import Path
import sys
import ctypes
import struct
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_THUMB, UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_SP, UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3
from unicorn.arm_const import UC_ARM_REG_R4, UC_ARM_REG_R5, UC_ARM_REG_R6, UC_ARM_REG_R7, UC_ARM_REG_R8
from unicorn.arm_const import UC_ARM_REG_R11, UC_ARM_REG_LR, UC_ARM_REG_PC

archive = Path(sys.argv[1]).read_bytes()
uc = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
uc.mem_map(0, 0x800000)
uc.mem_write(0x4000, archive[0x4000:0x800000])
uc.mem_map(0x1000000, 0x20000)
sp = 0x1008000
deck = 0x1010000
payload = 0x1011000
clock = 0x1012000
sentinel = 0x1013000
beat = 4096
bar = 4 * beat
regs = [UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3, UC_ARM_REG_R4,
        UC_ARM_REG_R5, UC_ARM_REG_R6, UC_ARM_REG_R7, UC_ARM_REG_R8]

def put64(addr, value):
    uc.mem_write(addr, struct.pack("<q", value))

def get64(addr):
    return struct.unpack("<q", uc.mem_read(addr, 8))[0]

def put32(addr, value):
    uc.mem_write(addr, struct.pack("<I", value & 0xffffffff))

def reg64(lo, hi):
    return struct.unpack("<q", struct.pack("<II", uc.reg_read(lo), uc.reg_read(hi)))[0]

# Convert source and beat coordinates with an identity map. Give the deck one audio source.
def stubs(_, addr, _size, _state):
    if addr in (0x176c00, 0x176368):
        put64(uc.reg_read(UC_ARM_REG_R0), reg64(UC_ARM_REG_R2, UC_ARM_REG_R3))
    elif addr == 0x5d04cc:
        n = reg64(UC_ARM_REG_R0, UC_ARM_REG_R1)
        d = reg64(UC_ARM_REG_R2, UC_ARM_REG_R3)
        q = abs(n) // abs(d) * (-1 if (n < 0) != (d < 0) else 1)
        uc.reg_write(UC_ARM_REG_R0, q & 0xffffffff)
        uc.reg_write(UC_ARM_REG_R1, (q >> 32) & 0xffffffff)
    else:
        return
    uc.reg_write(UC_ARM_REG_PC, uc.reg_read(UC_ARM_REG_LR))

uc.hook_add(UC_HOOK_CODE, stubs)

def prepare(synced):
    uc.mem_write(sp - 0x1000, bytes(0x2000))
    uc.mem_write(deck, bytes(0x400))
    uc.mem_write(payload, bytes(0x100))
    uc.reg_write(UC_ARM_REG_SP, sp)
    uc.reg_write(UC_ARM_REG_LR, sentinel | 1)
    uc.mem_write(deck + 0x14, bytes([synced]))
    uc.reg_write(UC_ARM_REG_R11, deck)

def source_bar(tapped, synced):
    prepare(synced)
    put32(deck + 0x30, clock + 0x100)
    put32(deck + 0x34, clock + 0x104)
    put32(clock + 0x100, clock + 0x200)
    put64(payload, tapped)
    put64(payload + 0x10, bar)
    put32(sp, 0)
    put32(sp + 4, payload + 0x20)
    for reg, value in zip(regs, [deck, clock, payload, payload + 0x10]):
        uc.reg_write(reg, value)
    uc.emu_start(0x1808ff, sentinel, count=1000)
    return get64(payload + 0x20)

def choose_clock(source, reference, quantize, synced):
    prepare(synced)
    put64(sp + 0x30, quantize if synced else 0)
    put64(sp + 0x60, source)
    put64(sp + 0x84, reference)
    put64(payload + 0xc, bar)
    uc.mem_write(payload + 0x2d, b"\x01")
    uc.reg_write(UC_ARM_REG_R5, clock)
    uc.reg_write(UC_ARM_REG_R6, 0)
    uc.reg_write(UC_ARM_REG_R8, payload)
    uc.emu_start(0x4d8f1, 0x4dc1c, count=1000)
    return get64(sp + 0x84)

def schedule_deck(source, reference, synced):
    prepare(synced)
    put64(deck + 0x3c, source)
    put32(sp + 0x24, deck)
    put32(sp + 0x28, reference)
    put32(sp + 0x30, source)
    put64(sp + 0x3c, source)
    put64(sp + 0x44, reference)
    uc.reg_write(UC_ARM_REG_R0, 1)
    uc.reg_write(UC_ARM_REG_R4, clock)
    uc.reg_write(UC_ARM_REG_R5, (source >> 32) & 0xffffffff)
    uc.reg_write(UC_ARM_REG_R7, sp + 0x80)
    uc.reg_write(UC_ARM_REG_R8, deck + 0x3c)
    uc.reg_write(UC_ARM_REG_R11, (reference >> 32) & 0xffffffff)
    uc.emu_start(0x181389, 0x1816f2, count=1000)
    return get64(sp + 0x3c), get64(sp + 0x44)

class Entry(ctypes.Structure):
    _fields_ = [("source_beat", ctypes.c_double), ("reference_beat", ctypes.c_double)]

def load_host_transport():
    return ctypes.CDLL(sys.argv[2])


def compare_stripe():
    plan = load_host_transport().tdj_stripe_preview_jump_plan
    plan.argtypes = [ctypes.c_double, ctypes.c_double, ctypes.c_bool, ctypes.c_bool]
    plan.restype = Entry
    taps = [0, 1, 2*beat, bar - 1, bar, 32*beat + 3*beat, 32*beat + 3*beat - 1]
    phases = [0, 1, beat // 4, 3 * beat // 4, beat - 1, beat, beat + 1, 2*beat, bar - 1, bar]
    count = 0
    differences = []
    for tapped, phase, quantize, synced in product(taps, phases, [beat // 4, beat // 2, beat, bar], [False, True]):
        ref = 8 * bar + phase
        source = source_bar(tapped, synced)
        original = schedule_deck(source, choose_clock(source, ref, quantize, synced), synced)
        replica = plan(tapped / beat, ref / beat, synced, quantize == bar)
        expected = (round(replica.source_beat * beat), round(replica.reference_beat * beat))
        if original != expected:
            differences.append((tapped / beat, ref / beat, quantize / beat, synced, original, expected))
        else:
            count += 1
    print(f"{count} archive and GenErik timing comparisons matched.")
    if differences:
        print(f"First differences (tap, clock, size, sync, original, GenErik): {differences[:6]}")
        raise SystemExit(3)


if __name__ == "__main__":
    compare_stripe()
