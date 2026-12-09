"""Replay Play and lift during a quantised waveform audition on a stopped TDJ1 deck."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, get, pair, put, regs, root, stack, voice
from arm_native_stored_loop import create_restored_cue
from arm_queued_slice_pad_overlap import QueuedOverlap
from arm_stored_loop_recall import call, clock, replay, write_pair
from arm_superslicer_row_ownership import initialize_modes


class PlayDuringSlice(QueuedOverlap):
    def __init__(self, flux, entered, lift, phase_offset=None, lift_delay=32):
        super().__init__(True, False, False, flux, 0)
        self.entered = entered
        self.lift = lift
        self.phase_offset = phase_offset
        self.lift_delay = lift_delay
        self.phase = "touch"
        self.replacement = []

    def intercept(self, cpu, address):
        if self.phase == "play" and address == 0x18F176:
            # Supply the renderer's position report through its usual source and sample clock fields.
            write_pair(cpu.reg_read(regs[2]), self.report_stamp)
            cpu.reg_write(regs[0], round(self.report_tick * 22050 / beat))
            cpu.reg_write(regs[1], 0)
        elif self.phase == "lift" and address in (0x179638, 0x1791E0):
            # Capture the replacement request. Keep the old slice dispatcher available for inspection.
            sp = cpu.reg_read(UC_ARM_REG_SP)
            tick = pair(*(cpu.reg_read(reg) for reg in regs[2:]))
            geometry = tuple(pair(*get(sp + offset, 2)) for offset in (0, 8, 16))
            self.replacement.append((address, tick, geometry))
        elif self.phase in ("play", "lift") and address in (0x180558, 0x20C0BA, 0x20C160):
            # Exercise native clock setup and loop return.
            return True
        else:
            return super().intercept(cpu, address)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
        return True

    def dispatch_until(self, tick):
        self.dispatching = True
        self.commands.clear()
        put(stack, 0)
        call(0x17B118, voice, self.master, tick, 0)
        self.dispatching = False
        return list(self.commands)

    def check(self, mode, _press_events):
        assert mode == 9
        deadline, = self.launches
        assert self.snapshot() == (1, (0, 1))
        assert self.tick < deadline and not self.direct_reads
        start = (2 * beat + beat // 4) * 22050 // beat
        entry = (deadline, start, 22050 // 8)
        # The fixture enters state 9 directly. Set its loop return flag via the native setter.
        call(0x17E550, deck, 1)
        if self.entered:
            assert self.dispatch_until(deadline + 1) == [entry]
            self.tick = deadline + 80
            write_pair(root + 0x804, self.tick)
        self.report_tick = 2 * beat + (beat // 4 + 80 if self.entered else 0)
        if self.phase_offset is not None:
            self.report_tick = 2 * beat + (self.tick + self.phase_offset) % beat
        self.report_stamp = 320000 + (self.tick - clock) * 22050 // beat
        write_pair(self.master + 0x24, self.report_stamp)
        # The Play controller uses its own copy of the master clock.
        put(root + 0xA98, *get(self.master, 12))
        before = tuple(get(deck + offset, 2) for offset in (0x3C, 0x44, 0xDC))
        self.phase = "play"
        call(0x4CED8, root, 1, 0, 0)
        assert self.snapshot() == (1, (1, 0))
        assert tuple(get(deck + offset, 2) for offset in (0x3C, 0x44, 0xDC)) == before
        assert pair(*get(voice + 0x84, 2)) == deadline
        assert self.launches == [deadline] and not self.direct_reads
        assert not self.replacement
        assert arm.mem_read(deck + 0xF1, 1)[0] == 1
        assert abs(pair(*get(deck + 0xFC, 2)) - self.report_tick) <= 1
        self.check_after_play(deadline, entry)

    def check_after_play(self, deadline, entry):
        if self.lift:
            self.phase = "lift"
            self.tick += self.lift_delay - 32
            self.touch_event(0xC4)
            assert self.snapshot() == (0, (1, 0))
            (route, tick, (lower, upper, source)), = self.replacement
            assert route == 0x179638 and tick == self.tick
            assert (lower, upper) == (2 * beat, 3 * beat) and lower <= source < upper
            projected = self.report_tick + self.lift_delay
            phase_difference = (tick - projected + beat // 4) % (beat // 2) - beat // 4
            expected = projected + phase_difference if abs(phase_difference) < 0.0125 * beat else projected
            # Frame-to-tick conversion and clock projection can each round by one tick.
            error = (source - expected + beat // 2) % beat - beat // 2
            assert abs(error) <= 2, (self.report_tick, tick, source, expected)
            assert arm.mem_read(deck + 0xF1, 1)[0] == self.flux
        assert get(deck + 0x1C, 4) == (2 * beat, 0, 3 * beat, 0)
        assert self.dispatch_until(max(deadline, self.tick) + 1) == ([] if self.entered or self.lift else [entry])


class StopAfterSlicePlay(PlayDuringSlice):
    def __init__(self, flux, entered, move_column=None, hold_reentry=False):
        super().__init__(flux, entered, False)
        self.move_column = move_column
        self.hold_reentry = hold_reentry

    def check_after_play(self, deadline, _entry):
        # Supply the playing indicator consumed by the Play button's Stop route.
        arm.mem_write(deck + 0xBC, b"\1")
        self.tick += 32
        write_pair(root + 0x804, self.tick)
        call(0x4CED8, root, 1, 0, 0)
        assert arm.mem_read(deck + 0xC3, 1) == b"\1"
        # Service the Stop request through the native voice stop handler.
        call(0x181928, deck, self.master, self.tick, 0)
        assert self.snapshot() == (1, (0, 0))
        assert self.dispatch_until(max(deadline, self.tick) + 1) == []
        if self.move_column is not None:
            self.phase = "move"
            previous_requests = len(self.launches)
            self.touch_index = self.move_column
            requests = self.touch_event(0xC3)
            if self.move_column == 2:
                assert not requests and len(self.launches) == previous_requests
                assert self.snapshot() == (1, (0, 0))
            else:
                assert requests == {"slice request"} and len(self.launches) == previous_requests + 1
                assert self.launches[-1] == (self.tick + beat // 4 - 1) // (beat // 4) * (beat // 4)
                assert self.snapshot() == (1, (0, 1))
                if self.hold_reentry:
                    reentry = self.launches[-1]
                    assert self.dispatch_until(reentry) == []
                    source = (2 * beat + self.move_column * (beat // 8)) * 22050 // beat
                    assert self.dispatch_until(reentry + 1) == [(reentry, source, 22050 // 8)]
                    self.tick = reentry + 1
        self.phase = "lift"
        self.touch_event(0xC4)
        assert self.snapshot() == (0, (0, 0)) and not self.replacement
        if self.move_column is not None:
            assert self.dispatch_until(max(self.launches) + 1) == []


if __name__ == "__main__":
    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    options = list(product((False, True), (False, True), (False, True), (beat // 4, beat // 2, beat, 4 * beat)))
    for flux, entered, lift, quantum in options:
        replay(9, False, True, flux, True, quantum, 0, seek, length, 0xC4, restored_cue=record,
               clock_probe=PlayDuringSlice(flux, entered, lift), press=0xC2)
    print(f"{len(options)} archived Play and lift comparisons during stopped waveform audition passed")
    offsets = list(product((False, True), (False, True), (-96, -28, 0, 28, 96), (32, 160)))
    for flux, entered, offset, delay in offsets:
        if entered:
            delay += beat
        replay(9, False, True, flux, True, beat, 0, seek, length, 0xC4, restored_cue=record,
               clock_probe=PlayDuringSlice(flux, entered, True, offset, delay), press=0xC2)
    print(f"{len(offsets)} archived projected loop returns and phase corrections passed")
    stops = list(product((False, True), (False, True), (beat // 4, beat // 2, beat, 4 * beat)))
    for flux, entered, quantum in stops:
        replay(9, False, True, flux, True, quantum, 0, seek, length, 0xC4, restored_cue=record,
               clock_probe=StopAfterSlicePlay(flux, entered), press=0xC2)
    print(f"{len(stops)} archived Play-to-Stop and lift comparisons passed")
    moves = list(product((False, True), (False, True), (2, 4)))
    for flux, entered, column in moves:
        replay(9, False, True, flux, True, beat, 0, seek, length, 0xC4, restored_cue=record,
               clock_probe=StopAfterSlicePlay(flux, entered, move_column=column), press=0xC2)
    print(f"{len(moves)} archived same-column and changed-column moves after Stop passed")
    holds = list(product((False, True), repeat=2))
    for flux, entered in holds:
        replay(9, False, True, flux, True, beat, 0, seek, length, 0xC4, restored_cue=record,
               clock_probe=StopAfterSlicePlay(flux, entered, move_column=4, hold_reentry=True), press=0xC2)
    print(f"{len(holds)} archived holds through the new slice deadline passed")
