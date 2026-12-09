"""Trace the TDJ1 playing flag during slice promotion, display refresh and Stop."""

from itertools import product

from unicorn import UC_HOOK_MEM_WRITE
from unicorn.arm_const import UC_ARM_REG_PC

from arm_hotcue_launch import arm, beat, deck, root, voice
from arm_native_stored_loop import create_restored_cue
from arm_stored_loop_recall import call, controller, replay, write_pair
from arm_superslicer_row_ownership import initialize_modes
from arm_waveform_slice_play_handoff import PlayDuringSlice


class SlicePlayReport(PlayDuringSlice):
    def __init__(self, flux, entered, lift):
        super().__init__(flux, entered, lift)
        self.read_native_display = False
        self.playing_writes = []

    def intercept(self, cpu, address):
        if self.read_native_display and address == 0x17F468:
            return True
        return super().intercept(cpu, address)

    def record_playing(self, cpu, _access, _address, _size, value, _data):
        self.playing_writes.append((cpu.reg_read(UC_ARM_REG_PC), value))

    def check(self, mode, press_events):
        watch = arm.hook_add(UC_HOOK_MEM_WRITE, self.record_playing, begin=deck + 0xBC, end=deck + 0xBC)
        try:
            super().check(mode, press_events)
        finally:
            arm.hook_del(watch)

    def check_after_play(self, deadline, entry):
        assert arm.mem_read(deck + 0xBC, 1) == b"\0"
        assert not self.playing_writes
        if self.lift:
            super().check_after_play(deadline, entry)
            assert arm.mem_read(deck + 0xBC, 1) == b"\0"
            assert not self.playing_writes
            return

        self.read_native_display = True
        ticks = (self.tick, self.tick + 64) if self.entered else (deadline - 1, deadline, deadline + 1)
        for tick in ticks:
            assert self.dispatch_until(tick) == ([entry] if not self.entered and tick > deadline else [])
            write_pair(root + 0x804, tick)
            report = root + 0x9A00
            arm.mem_write(report, bytes(0x80))
            call(0x17F468, deck, self.master, report)
            assert arm.mem_read(deck + 0xBC, 1) == b"\0"
        assert not self.playing_writes

        # Invoke the separate start handler as a positive control.
        call(0x37498, controller, self.timing, 1)
        assert self.playing_writes == [(0x17FF3E, 1)]
        assert arm.mem_read(deck + 0xBC, 1) == b"\1"
        call(0x4CED8, root, 1, 0, 0)
        assert arm.mem_read(deck + 0xC3, 1) == b"\1"
        call(0x181928, deck, self.master, ticks[-1], 0)
        assert self.playing_writes == [(0x17FF3E, 1), (0x181990, 0)]
        assert self.snapshot() == (1, (0, 0))
        assert not self.dispatch_until(ticks[-1] + beat)


if __name__ == "__main__":
    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    cases = list(product((False, True), repeat=3))
    for flux, entered, lift in cases:
        replay(9, False, True, flux, True, beat // 4, 0, seek, length, 0xC4, restored_cue=record,
               clock_probe=SlicePlayReport(flux, entered, lift), press=0xC2)
    print(f"{len(cases)} archived slice promotion, display, lift and native Stop cases passed")
