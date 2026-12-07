import ctypes
from pathlib import Path
import sys
import random
import struct
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_THUMB
from unicorn.arm_const import UC_ARM_REG_SP

binary = Path(sys.argv[1]).read_bytes()
arm = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
arm.mem_map(0x17e000, 0x2000)
arm.mem_write(0x17e000, binary[0x17e000:0x180000])
arm.mem_map(0x200000, 0x2000)
stack = 0x200800
arm.reg_write(UC_ARM_REG_SP, stack)
plan = ctypes.CDLL(sys.argv[2]).tdj_grid_edit_beat_plan
plan.argtypes = [ctypes.c_double] * 4 + [ctypes.c_bool]
plan.restype = ctypes.c_double

def original(projected, master, block):
    start, end, projected_offset, master_offset = block
    arm.mem_write(stack + projected_offset, struct.pack("<q", projected))
    arm.mem_write(stack + master_offset, struct.pack("<q", master))
    arm.emu_start(start, end, count=128)
    return struct.unpack("<q", arm.mem_read(stack + projected_offset, 8))[0]

rng = random.Random(623)
vectors = [(a, b) for a in (-32768, -16384, -8192, 0, 8192, 16384, 32768)
           for b in (-32768, -16384, -8192, 0, 8192, 16384, 32768)]
vectors += [(rng.randrange(-32768, 2_000_000), rng.randrange(-32768, 2_000_000)) for _ in range(1000)]
blocks = {
    "paired phase and downbeat": (0x17ef0f, 0x17efce, 0x70, 0x60),
    "tempo fit": (0x17eb83, 0x17ec4a, 0x80, 0x70),
}
all_errors = []
for label, block in blocks.items():
    errors = []
    for projected, master in vectors:
        expected = original(projected, master, block)
        actual = plan(projected / 4096, master / 4096, -1e5, 1e5, False) * 4096
        if expected != actual:
            errors.append((projected, master, expected, actual))
    print(f"{label}: {len(vectors) - len(errors)}/{len(vectors)} matched the ARMv7 bar selector")
    if errors:
        print("First mismatches:", errors[:6])
        all_errors.extend(errors)
if all_errors:
    raise SystemExit(3)
