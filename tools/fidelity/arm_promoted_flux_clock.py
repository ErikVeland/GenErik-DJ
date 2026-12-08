"""Compare the unsynced Flux deadline with the two archived clock conversions."""

from ctypes import CDLL, c_double
from itertools import product
import json
from pathlib import Path
from struct import pack, unpack
from sys import argv

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, get, pair, put, regs
from arm_playing_hotcue_render import call, engine_clock
from arm_stored_loop_recall import write_pair


def convert_numeric(cpu, address, _size, _data):
    low, high = (cpu.reg_read(reg) for reg in regs[:2])
    if address == 0x5D055C:
        low, = unpack("<I", pack("<f", pair(low, high)))
    elif address == 0x5D054C:
        low, high = unpack("<II", pack("<d", pair(low, high)))
    else:
        value = int(unpack("<d", pack("<II", low, high))[0])
        low, high = value & 0xFFFFFFFF, (value >> 32) & 0xFFFFFFFF
    cpu.reg_write(regs[0], low)
    cpu.reg_write(regs[1], high)
    cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))


def deadline(elapsed, bpm, origin, origin_tick):
    write_pair(engine_clock, origin)
    write_pair(engine_clock + 8, origin_tick)
    cpu_bpm, = unpack("<I", pack("<f", bpm))
    put(engine_clock + 16, cpu_bpm)
    output = engine_clock + 0x140
    requested_frame = origin + elapsed + 512
    call(0x1737C8, output, engine_clock, requested_frame & 0xFFFFFFFF, requested_frame >> 32)
    call(0x173748, engine_clock, *get(output, 2))
    scheduled = pair(*(arm.reg_read(reg) for reg in regs[:2]))
    return max(0, scheduled - origin - elapsed)


def compare(library):
    planner = CDLL(str(Path(library).resolve())).tdj_promoted_hotcue_unsynced_delay
    planner.argtypes = [c_double] * 3
    planner.restype = c_double
    positions = (-4096, -2048, -512, 0, 1, 64, 96, 128, 256, 511, 512, 639, 640, 768, 1024, 2688, 22050, 991013)
    tempos = (53, 57.3, 69.8, 77, 88, 90.1, 96, 107.232, 110, 117, 120, 124.2, 137, 145.2, 150, 158, 171.21, 199)
    origins = ((0, 0), (10501, -1224), (22457, 241), (2**32 + 100011, 29637))
    rows = []
    hooks = [arm.hook_add(UC_HOOK_CODE, convert_numeric, begin=address, end=address)
             for address in (0x5D055C, 0x5D054C, 0x5D050C)]
    try:
        for bpm, (origin, origin_tick), elapsed in product(tempos, origins, positions):
            archived = deadline(elapsed, bpm, origin, origin_tick)
            native = planner(elapsed, bpm, 44100)
            assert native == archived, (bpm, origin, origin_tick, elapsed, archived, native)
            rows.append({"bpm": bpm, "origin_frame": origin, "origin_tick": origin_tick, "elapsed": elapsed,
                         "archive_delay": archived, "native_delay": native})
    finally:
        for hook in hooks:
            arm.hook_del(hook)
    return rows


if __name__ == "__main__":
    print(json.dumps(compare(argv[2]), indent=2))
