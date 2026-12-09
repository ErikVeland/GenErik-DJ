"""Replay TDJ1's live Sync setter through the voice dispatch boundary."""

from itertools import product
from struct import pack, unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, get, put, regs
from compare_key_lock import ArchiveStretch, float_word, long_word, word_float


def replay(archive):
    clock = archive.allocate(0x20)
    slots = archive.allocate(0x10)
    players = [archive.allocate(0x400) for _ in range(2)]
    voices = [archive.allocate(0x220) for _ in players]
    calls = []

    def bridge(cpu, address, _size, _context):
        owner, clock_or_value, time_pointer, _ = (cpu.reg_read(reg) for reg in regs)
        if address == 0x33164A:
            assert owner in [voice + 0xBC for voice in voices]
            cpu.reg_write(regs[0], 1)
        elif address == 0x3316A2:
            cpu.reg_write(regs[0], float_word(source_bpms[voices.index(owner - 0xBC)]))
        elif address == 0x177C98:
            assert clock_or_value == clock
            calls.append((owner, long_word(*get(time_pointer, 2))))
        else:
            assert address == 0x17DC78 and owner in players
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    for address in (0x33164A, 0x3316A2, 0x177C98, 0x17DC78):
        arm.hook_add(UC_HOOK_CODE, bridge, begin=address, end=address)
    archive.imports[0x5D054C] = lambda low, high, *_: unpack("<II", pack("<d", float(long_word(low, high))))
    cases = 0
    source_bpms = (120, 128)
    for tempo, enabled, live in product((96, 150), (0, 1), (0, 1)):
        calls.clear()
        put(clock + 0x10, float_word(tempo))
        for index, (player, voice) in enumerate(zip(players, voices)):
            slot = slots + 4 * index
            put(slot, voice)
            put(player + 0x30, slot, slot + 4)
            put(voice + 0x124, float_word(1))
            arm.mem_write(voice + 0x118, bytes((1 - enabled,)))
            archive.call(0x181A40, player, clock, 40000, 0, stack_args=(enabled, live))
            assert arm.mem_read(player + 0x14, 1)[0] == enabled
            assert arm.mem_read(voice + 0x118, 1)[0] == enabled
            expected_rate = tempo / source_bpms[index] if enabled else 1
            assert abs(word_float(get(player + 0x190)[0]) - expected_rate) < 1e-6
            cases += 1
        assert [owner for owner, _ in calls] == (voices if live else [])
        if live:
            assert calls[0][1] == calls[1][1] and calls[0][1] >= 40000
    print(f"{cases} archived Sync setters passed through the voice dispatch boundary.")


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay(archive)
    finally:
        archive.accelerate.close()
