import ctypes
from random import Random
from pathlib import Path
import sys
from struct import pack, unpack
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_THUMB, UC_HOOK_CODE
from unicorn.arm_const import (
    UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3,
    UC_ARM_REG_SP, UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_FPEXC, UC_ARM_REG_C1_C0_2,
)

archive = Path(sys.argv[1]).read_bytes()
arm = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
for address, length in [(0x173000, 0xa000), (0x18e000, 0x1000), (0x20c000, 0x1000),
                        (0x331000, 0x1000), (0x42e000, 0x1000), (0x5d0000, 0x2000)]:
    arm.mem_map(address, length)
    arm.mem_write(address, archive[address:address+length])
arm.mem_map(0x800000, 0x10000)
deck, stamp, result, stop, clock, stack = (0x800000, 0x801000, 0x802000, 0x803000, 0x804000, 0x808000)
arm.reg_write(UC_ARM_REG_C1_C0_2, 0xf00000)
arm.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
R0, R1, R2, R3 = UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3
flux_beat = 0
bpm = 120
released = None

def putq(address, x):
    arm.mem_write(address, pack("<q", x))

def getq(address):
    return unpack("<q", arm.mem_read(address, 8))[0]

def get_pair(a, b):
    return unpack("<q", pack("<II", arm.reg_read(a), arm.reg_read(b)))[0]

def put_pair(a, b, x):
    lo, hi = unpack("<II", pack("<q", x))
    arm.reg_write(a, lo)
    arm.reg_write(b, hi)

def u32(number):
    return unpack("<I", pack("<f", float(number)))[0]

def hook(vm, address, size, data):
    global released
    if address == 0x173748:
        put_pair(R0, R1, get_pair(R1, R2))  # Stub wall-clock conversion.
    elif address == 0x1737c8:
        putq(arm.reg_read(R0), flux_beat)  # Supply the uncorrected continuing song beat.
    elif address == 0x5d054c:
        put_pair(R0, R1, unpack("<q", pack("<d", float(get_pair(R0, R1))))[0])
    elif address == 0x5d050c:
        put_pair(R0, R1, int(unpack("<d", pack("<q", get_pair(R0, R1)))[0]))
    elif address == 0x5d055c:
        arm.reg_write(R0, u32(get_pair(R0, R1)))
    elif address == 0x33164a:
        arm.reg_write(R0, 1)  # An existing fixed grid.
    elif address == 0x3316a2:
        arm.reg_write(R0, u32(bpm))
    elif address == 0x1791e0:
        released = getq(arm.reg_read(UC_ARM_REG_SP))
    elif address not in (0x17b118, 0x18e3b0, 0x331a7c, 0x42ee18):
        return
    vm.reg_write(UC_ARM_REG_PC, vm.reg_read(UC_ARM_REG_LR))

arm.hook_add(UC_HOOK_CODE, hook)

def run(start, values):
    for reg, value in zip((R0, R1, R2, R3), values):
        arm.reg_write(reg, value)
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_LR, stop|1)
    try:
        arm.emu_start(start|1, stop, count=1000)
    except Exception as error:
        raise RuntimeError(f"PC {arm.reg_read(UC_ARM_REG_PC):x}") from error
    assert arm.reg_read(UC_ARM_REG_PC) == stop

def select_flux(continuing, reference, sync=True):
    global flux_beat
    flux_beat = continuing
    arm.mem_write(deck, bytes(512))
    arm.mem_write(deck+1, bytes([1]))
    putq(stamp, reference)
    putq(stack, int(sync))
    run(0x20c160, (deck, clock, stamp, result))
    return getq(result)

def deliver_flux(beat, reference):
    global released
    released = None
    arm.mem_write(deck, bytes(512))
    arm.mem_write(deck+0x4c, bytes([1]))
    putq(stack, beat)
    putq(stack+8, 0)
    run(0x1790e8, (deck, clock, reference & 0xffffffff, reference>>32))
    return released

def source_sample(beat, new_bpm, anchor_time):
    global bpm
    bpm = new_bpm
    arm.mem_write(deck, bytes(512))
    putq(deck+0x160, anchor_time)
    run(0x1785f0, (deck, beat & 0xffffffff, beat>>32, 0))
    return get_pair(R0,R1)

plan = ctypes.CDLL(sys.argv[2]).tdj_flux_exit_beat
plan.argtypes = [ctypes.c_double, ctypes.c_double]
plan.restype = ctypes.c_double
random = Random(625)
cases = [(a, b) for a in (-4096,-2048,-52,-51,0,51,52,2048,4096)
         for b in (-6144,-4096,-2048,-52,-51,0,51,52,2048,4096)]
for i in range(1000):
    ref = random.randrange(-30000, 2_000_000)
    drift = random.randrange(-400, 401)
    cases.append((ref + random.randrange(-12, 13)*2048 + drift, ref))
differences = []
for projected, reference in cases:
    original = select_flux(projected, reference)
    calculated = plan(projected/4096, reference/4096)*4096
    if calculated != original:
        differences.append((projected, reference, original, calculated))
print(f"{len(cases) - len(differences)}/{len(cases)} archived Flux Sync selections matched GenErik.")
if differences:
    print(f"First differences (continuing, reference, original, GenErik): {differences[:6]}")
    raise SystemExit(3)
