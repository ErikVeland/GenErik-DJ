from pathlib import Path
import sys
from struct import pack, unpack
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_THUMB, UC_HOOK_CODE
from unicorn.arm_const import (
    UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3,
    UC_ARM_REG_SP, UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_FPEXC,
    UC_ARM_REG_C1_C0_2,
)

binary = Path(sys.argv[1]).read_bytes()
arm = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
for address, length in [(0x173000, 0x9000), (0x331000, 0x1000), (0x42e000, 0x1000), (0x5d0000, 0x2000)]:
    arm.mem_map(address, length)
    arm.mem_write(address, binary[address:address+length])
arm.mem_map(0x200000, 0x10000)
stack, deck, clock, clock_query, result, stop = (0x208000, 0x200000, 0x201000, 0x202000, 0x203000, 0x204000)
arm.reg_write(UC_ARM_REG_C1_C0_2, 0xf00000)
arm.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
samples = []
schedule = []

def getpair(first, second):
    return unpack("<q", pack("<II", arm.reg_read(first), arm.reg_read(second)))[0]

def putpair(first, second, number):
    low, high = unpack("<II", pack("<q", number))
    arm.reg_write(first, low)
    arm.reg_write(second, high)

def put(address, number):
    arm.mem_write(address, pack("<q", number))

def get(address):
    return unpack("<q", arm.mem_read(address, 8))[0]

def hook(vm, address, size, data):
    if address == 0x5d04cc:  # ARM signed 64-bit division import
        dividend, divisor = getpair(UC_ARM_REG_R0, UC_ARM_REG_R1), getpair(UC_ARM_REG_R2, UC_ARM_REG_R3)
        quotient = abs(dividend) // abs(divisor)
        putpair(UC_ARM_REG_R0, UC_ARM_REG_R1, -quotient if (dividend < 0) != (divisor < 0) else quotient)
    elif address == 0x17b3c8:
        sp = arm.reg_read(UC_ARM_REG_SP)
        segment = (get(sp), get(sp+8), getpair(UC_ARM_REG_R2, UC_ARM_REG_R3))
        schedule.append(segment)
    elif address == 0x173748:
        putpair(UC_ARM_REG_R0, UC_ARM_REG_R1, getpair(UC_ARM_REG_R1, UC_ARM_REG_R2))
    elif address == 0x5d054c:
        number = getpair(UC_ARM_REG_R0, UC_ARM_REG_R1)
        putpair(UC_ARM_REG_R0, UC_ARM_REG_R1, unpack("<q", pack("<d", float(number)))[0])
    elif address == 0x5d055c:
        number = getpair(UC_ARM_REG_R0, UC_ARM_REG_R1)
        arm.reg_write(UC_ARM_REG_R0, unpack("<I", pack("<f", float(number)))[0])
    elif address == 0x331a7c or address == 0x42ee18:
        pass
    else:
        return
    vm.reg_write(UC_ARM_REG_PC, vm.reg_read(UC_ARM_REG_LR))

arm.hook_add(UC_HOOK_CODE, hook)

def setup(target, start, end, ticks_after):
    arm.mem_write(deck, bytes(0x240))
    arm.mem_write(deck+0x1c4, pack("<I", clock))
    arm.mem_write(deck+0x4c, b"\1")
    arm.mem_write(deck+0x58, b"\1\1")
    arm.mem_write(deck+0x130, b"\1")
    at = 0x1000000
    put(clock+0x24, at+ticks_after)
    put(clock_query, at+ticks_after)
    put(deck+0x5c, end-start)
    put(deck+0x64, start)
    put(deck+0x74, target)
    put(deck+0x84, at-target)
    put(deck+0x94, at//0x4000+1)
    return at

def original(target, start, end, ticks_after):
    setup(target, start, end, ticks_after)
    for reg, value in [(UC_ARM_REG_R0, deck), (UC_ARM_REG_R1, clock), (UC_ARM_REG_R2, clock_query),
                       (UC_ARM_REG_R3, result), (UC_ARM_REG_SP, stack), (UC_ARM_REG_LR, stop|1)]:
        arm.reg_write(reg, value)
    arm.emu_start(0x176451, stop, count=3000)
    assert arm.reg_read(UC_ARM_REG_PC) == stop
    return get(result)

def scheduled_segments(target, start, end, ticks_ahead):
    schedule.clear()
    at = setup(target, start, end, 0)
    arm.reg_write(UC_ARM_REG_R0, deck)
    arm.reg_write(UC_ARM_REG_R1, clock)
    putpair(UC_ARM_REG_R2, UC_ARM_REG_R3, at+ticks_ahead)
    arm.reg_write(UC_ARM_REG_SP, stack)
    arm.reg_write(UC_ARM_REG_LR, stop|1)
    put(stack, 1)
    arm.emu_start(0x17b119, stop, count=10000)
    assert arm.reg_read(UC_ARM_REG_PC) == stop
    return [(lo, hi, delta-at) for lo, hi, delta in schedule]

if __name__ == "__main__":
    start, end = 20000, 24000
    for target in [start-4001, start-4000, start-3999, start-400, start-1, start, start+1,
                   end-1, end, end+1, end+400, end+3999, end+4000, end+4001]:
        actual = original(target, start, end, 0)
        later = original(target, start, end, 550)
        segments = scheduled_segments(target, start, end, 2000)
        print(f"{target}: clock {actual}, after 550 ticks {later}, audio ranges {segments}")
