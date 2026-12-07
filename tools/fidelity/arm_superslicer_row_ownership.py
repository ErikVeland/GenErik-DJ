"""Replay mixed SuperSlicer rows through the TDJ1 controller and voice planner."""

from itertools import permutations, product

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R8, UC_ARM_REG_SP

from arm_hotcue_launch import archive, arm, beat, deck, get, message, put, regs, root, voice
from arm_native_stored_loop import create_restored_cue
from arm_slicer_contact_range import SliceRange
from arm_stored_loop_recall import replay


class MixedRows(SliceRange):
    def __init__(self, bank, rows, first_lifts, playing, flux):
        super().__init__((1, 5), first_lifts, playing, flux)
        self.bank = bank
        self.row, self.second_row = rows
        self.voice_lengths = []

    def intercept(self, cpu, address):
        if address == 0x51290 and not self.begun:
            handled = super().intercept(cpu, address)
            put(deck + 0x168, *self.bank)
            put(voice + 0x198, root + 0x8000)
            return handled
        if address == 0x32D996:
            r0, r1, r2, _ = (cpu.reg_read(reg) for reg in regs)
            if r0 == message and r1 == 0x3D:
                put(r2, self.row)
                cpu.reg_write(regs[0], 1)
                cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
                return True
        if address == 0x17778C:
            event = cpu.reg_read(UC_ARM_REG_SP) + 0x80
            self.voice_lengths.append(get(event + 0x0C)[0])
        if address == 0x17A4E2:
            # Brake uses the early return after planning one source entry.
            return super().intercept(cpu, 0x179C52)
        return super().intercept(cpu, address)

    def verify(self, low_column, high_column, row, changed=True):
        step = beat // 8
        start = 2 * beat + low_column * step
        end = 2 * beat + (high_column + 1) * step
        mode = self.bank[row]
        count = (end - start) // step
        assert self.range_requests == ([(start, end, count, mode)] if changed else []), self.range_requests
        if not changed:
            expected_entries = []
        elif mode == 9:
            expected_entries = [start]
        elif mode == 7:
            expected_entries = list(range(end, start, -step))
        else:
            expected_entries = list(range(start, end, step))
        assert self.voice_entries == expected_entries, (mode, self.voice_entries, expected_entries)
        expected_length = {1: 512, 2: 256, 5: 170, 7: 512, 9: 131072, 13: 383, 14: 682, 16: 512}[mode]
        assert self.voice_lengths == [expected_length] * len(expected_entries), (mode, self.voice_lengths)
        self.range_requests.clear()
        self.voice_entries.clear()
        self.voice_lengths.clear()

    def send_row(self, phase, contact, column, row):
        self.row = row
        return self.touch(phase, contact, column)

    def check(self, mode, _press_events):
        assert mode == 9
        first, second = self.row, self.second_row
        self.verify(1, 1, first)
        self.send_row(0xC2, 42, 5, second)
        self.verify(1, 5, first)
        new_second = (second + 1) % 3
        self.send_row(0xC3, 42, 5, new_second)
        self.verify(1, 5, first, changed=False)
        new_first = (first + 1) % 3
        self.send_row(0xC3, 41, 1, new_first)
        self.verify(1, 5, new_first)
        self.send_row(0xC3, 42, 0, new_second)
        self.verify(0, 1, new_first)
        if self.first_lifts:
            self.send_row(0xC4, 41, 1, new_first)
            self.verify(0, 0, new_second)
            release = self.send_row(0xC4, 42, 0, new_second)
        else:
            self.send_row(0xC4, 42, 0, new_second)
            self.verify(1, 1, new_first)
            release = self.send_row(0xC4, 41, 1, new_first)
        assert self.snapshot() == (0, (int(self.playing), 0))
        assert get(deck + 0x1C, 4) == (2 * beat, 0, 3 * beat, 0)
        assert release == ({"end slice voice"} if self.playing else {"stop voice"})


def initialize_modes():
    arm.mem_write(0x814000, archive[0x810000:0x811000])
    # Execute the table initialiser that fills the effect coefficients at launch.
    arm.reg_write(UC_ARM_REG_R8, 6)
    arm.emu_start(0x17D2EA | 1, 0x17D454, count=300)
    assert arm.reg_read(UC_ARM_REG_PC) == 0x17D454


if __name__ == "__main__":
    initialize_modes()
    banks = [(5, 2, 1), (9, 16, 7), (13, 1, 14)]
    for bank, offset in zip(banks, (0x32D2A0, 0x32D2B0, 0x32D2C0)):
        assert tuple(bank) == get(offset + 4, 3)[::-1]
    cases = list(product(banks, permutations(range(3), 2), product((False, True), repeat=4)))
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    for bank, rows, (first_lifts, playing, sync, flux) in cases:
        probe = MixedRows(bank, rows, first_lifts, playing, flux)
        replay(9, playing, sync, flux, True, beat, 0, seek, length, 0xA6,
               restored_cue=record, clock_probe=probe, press=0xC2)
    print(f"{len(cases)} archived mixed-row SuperSlicer cases passed")
