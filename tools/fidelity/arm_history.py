from pathlib import Path
import sys
from struct import pack, unpack

from unicorn import Uc, UC_ARCH_ARM, UC_MODE_THUMB, UC_HOOK_CODE
from unicorn.arm_const import (
    UC_ARM_REG_D9,
    UC_ARM_REG_D16,
    UC_ARM_REG_D17,
    UC_ARM_REG_FPEXC,
    UC_ARM_REG_LR,
    UC_ARM_REG_R0,
    UC_ARM_REG_R1,
    UC_ARM_REG_R2,
    UC_ARM_REG_R4,
    UC_ARM_REG_R5,
    UC_ARM_REG_R7,
    UC_ARM_REG_R11,
    UC_ARM_REG_R10,
    UC_ARM_REG_S16,
    UC_ARM_REG_S18,
    UC_ARM_REG_SP,
)

binary = Path(sys.argv[1]).read_bytes()
data = 0x900000
stack = data + 0x800
returned = data + 0x1000
deck_a, deck_b, other_track = 111, 222, 333
now = 100_000


def cpu_for(page):
    cpu = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
    cpu.mem_map(page, 0x1000)
    cpu.mem_write(page, binary[page : page + 0x1000])
    cpu.mem_map(data, 0x2000)
    cpu.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
    cpu.reg_write(UC_ARM_REG_SP, stack)
    cpu.reg_write(UC_ARM_REG_LR, returned | 1)
    return cpu


def write(cpu, offset, fmt, *values):
    cpu.mem_write(data + offset, pack("<" + fmt, *values))


def partner_update(counter, both_playing, mix_scalar, deck):
    cpu = cpu_for(0x225000)
    write(cpu, 0x18, "Q", deck_a)
    write(cpu, 0x34, "Q", deck_b)
    write(cpu, 0x59, "B", both_playing)
    write(cpu, 0x5c, "fII", mix_scalar, counter, now - 2)
    cpu.reg_write(UC_ARM_REG_R0, data)
    cpu.reg_write(UC_ARM_REG_R1, deck)
    cpu.reg_write(UC_ARM_REG_R2, now)
    cpu.emu_start(0x22520d, returned, count=100)
    partners = (
        unpack("<Q", cpu.mem_read(data + 0x2c, 8))[0],
        unpack("<Q", cpu.mem_read(data + 0x48, 8))[0],
    )
    return partners, unpack("<I", cpu.mem_read(data + 0x60, 4))[0]


def recent_or_loaded(age, loaded, playtime=20):
    cpu = cpu_for(0x1cc000)
    entry = data + 0x100
    write(cpu, 0, "II", entry, entry + 28)
    write(cpu, 0x100, "QIIIQ", other_track, now - age, playtime, 0, 0)
    if loaded:
        write(cpu, 0x18, "QII", other_track, now, 0)
    cpu.mem_write(stack + 0x18, pack("<I", data))
    cpu.mem_write(stack + 0x208, pack("<I", now))
    cpu.reg_write(UC_ARM_REG_R7, stack + 0x200)
    cpu.reg_write(UC_ARM_REG_R10, other_track)
    cpu.reg_write(UC_ARM_REG_R11, 0)

    visited = []
    def stop_on_exit(cpu, address, size, user_data):
        if address in (0x1cc2d6, 0x1cc680):
            visited.append(address)
            cpu.emu_stop()

    cpu.hook_add(UC_HOOK_CODE, stop_on_exit)
    cpu.emu_start(0x1cc225, 0x1cc700, count=110)
    assert visited
    score_reg = UC_ARM_REG_S16 if visited[0] == 0x1cc2d6 else UC_ARM_REG_S18
    return unpack("<f", pack("<I", cpu.reg_read(score_reg)))[0]


def good_match_score(is_same_id):
    cpu = cpu_for(0x1cc000)
    cpu.mem_write(stack + 0x10, pack("<III", 0, 0, other_track))
    cpu.reg_write(UC_ARM_REG_R4, 0)
    cpu.reg_write(UC_ARM_REG_R5, other_track if is_same_id else deck_a)
    cpu.reg_write(UC_ARM_REG_D9, int.from_bytes(pack("<ff", 20.0, 20.0), "little"))
    cpu.reg_write(UC_ARM_REG_D16, int.from_bytes(pack("<d", 0.0), "little"))
    cpu.reg_write(UC_ARM_REG_D17, int.from_bytes(pack("<d", 0.0), "little"))
    cpu.reg_write(UC_ARM_REG_S16, int.from_bytes(pack("<f", 50.0), "little"))
    cpu.emu_start(0x1cc64f, 0x1cc680, count=30)
    return unpack("<f", pack("<I", cpu.reg_read(UC_ARM_REG_S18)))[0]


for input_values, expected in [
    ((1199, 1, 0.0, 0), ((0, 0), 1200)),
    ((1200, 1, 0.499, 0), ((deck_b, deck_a), 1201)),
    ((1200, 1, -0.499, 0), ((deck_b, deck_a), 1201)),
    ((1200, 1, 0.5, 0), ((0, 0), 1200)),
    ((1200, 0, 0.0, 0), ((0, 0), 1200)),
    ((1200, 1, 0.0, 1), ((0, 0), 1200)),
]:
    actual = partner_update(*input_values)
    print("qualifying updates, both decks gate, mixer value, deck", input_values, "->", actual)
    assert actual == expected, (input_values, actual, expected)

for age, loaded, expected in [
    (0, False, -100), (900, False, -50), (1800, False, 0), (1801, False, 0),
    (0, True, -1000),
]:
    actual = recent_or_loaded(age, loaded)
    print("age, loaded", (age, loaded), "->", actual)
    assert actual == expected, (age, loaded, actual, expected)

for matching, expected in [(False, 50.0), (True, 60.0)]:
    actual = good_match_score(matching)
    print("same stored match ID", matching, "->", actual)
    assert actual == expected, (matching, actual, expected)
