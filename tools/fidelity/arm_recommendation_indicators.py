"""Replay the compatibility flags written for a TDJ1 recommendation row."""
import json
from itertools import product
from struct import pack

from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, get, put, regs, stack

base = 0x1610000
arm.mem_map(base, 0x1000)
parent = base
controls = base + 0x100
analysis = base + 0x300
row = base + 0x500


def flags(seed_key, candidate_key, reference_tempo, candidate_tempo):
    arm.mem_write(base, bytes(0x1000))
    arm.mem_write(stack, bytes(0x700))
    put(stack + 0x24, seed_key, parent, row)
    put(parent + 4, controls)
    put(stack + 0x594 + 0x74, analysis)
    arm.mem_write(controls + 0xCC, pack('<f', reference_tempo))
    arm.mem_write(analysis + 0x7C, pack('<f', candidate_tempo))
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(regs[1], candidate_key)
    # Enter after the two key lookups and stop after the native flag store.
    stop = 0x1B4AD0
    arm.emu_start(0x1B45BF, stop, count=1000)
    assert arm.reg_read(UC_ARM_REG_PC) == stop
    return get(row + 0x44)[0]


if __name__ == '__main__':
    tempos = ((117, 0x2000), (117.01, 0x1000), (120, 0x1000), (122.99, 0x1000),
              (123, 0x2000), (125.49, 0x2000), (125.5, 0x4000),
              (126, 0x4000), (60, 0x4000))
    keys = ((0, 0x100), (21, 0x100), (7, 0x200), (5, 0x200), (2, 0x400))
    for (tempo, tempo_mask), (key, key_mask) in product(tempos, keys):
        assert flags(0, key, 120, tempo) == tempo_mask | key_mask, (tempo, key)
    assert flags(0, 0, 126, 122) == 0x2100
    raw = [(seed, candidate, tempo, flags(seed, candidate, 120, tempo))
           for (seed, candidate), tempo in product(((0, 1000), (1000, 0), (1000, 1000), (0, 0)), (0, 120))]
    print(json.dumps(dict(valid_cases=len(tempos) * len(keys) + 1, tempo_masks=tempos,
                          harmonic_masks=keys, raw_missing_cases=raw), indent=2))
