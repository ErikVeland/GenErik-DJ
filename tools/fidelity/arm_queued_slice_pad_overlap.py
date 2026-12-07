"""Replay stored-loop pads during a quantised TDJ1 waveform slice start."""

from itertools import product
from unicorn.arm_const import UC_ARM_REG_LR

from arm_hotcue_launch import arm, beat, deck, get, pair, put, regs, root, stack, voice
from arm_native_stored_loop import create_restored_cue
from arm_stored_loop_recall import call, clock, replay, time_per_beat, write_pair
from arm_stutter_sequence import StutterSequence
from arm_superslicer_row_ownership import initialize_modes


class QueuedOverlap(StutterSequence):
    def __init__(self, wave_first, pad_lifts_first, playing, flux, cue_frame):
        super().__init__(2, (2, 4), beat // 8, True, playing, flux)
        self.wave_first = wave_first
        self.pad_lifts_first = pad_lifts_first
        self.cue_frame = cue_frame
        self.tick = clock
        self.slicer_quantise = True
        self.launches = []
        self.direct_reads = []

    def intercept(self, cpu, address):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        if address == 0x51290 and not self.begun:
            handled = super().intercept(cpu, address)
            put(deck + 0x168, 1, 1, 1)
            put(self.master, 320000, 0, self.tick, 0, 0x42F00000)
            return handled
        if address == 0x35FFC:
            # The controller receives the current clock and the Slicer Quantise option.
            write_pair(r1 + 4, self.tick)
            arm.mem_write(r1 + 0x14, bytes((self.slicer_quantise,)))
        elif address in (0x17A5C0, 0x17A906):
            # Run the real release so it can discard any unrendered events.
            return True
        elif address == 0x1799B0:
            self.launches.append(pair(r2, r3))
        elif address == 0x18F24A and cpu.reg_read(UC_ARM_REG_LR) == 0x17BC77:
            self.direct_reads.append(pair(*get(r1 + 36, 2)))
        return super().intercept(cpu, address)

    def touch_event(self, code):
        self.tick += 32
        write_pair(root + 0x804, self.tick)
        return self.send(code)

    def check(self, mode, _press_events):
        assert mode == 9
        quarter = beat // 4
        deadline = (clock + quarter - 1) // quarter * quarter
        self.direct_reads.clear()
        self.touch_event(0xA4 if self.wave_first else 0xC2)
        assert self.launches == [deadline]
        assert self.tick < deadline
        wave_owns_voice = self.playing or not self.wave_first
        loop_start = 2 * beat if self.playing else 6 * beat
        slice_start = loop_start + beat // 4
        assert get(deck + 0x1C, 4) == (loop_start, 0, loop_start + beat, 0)
        if wave_owns_voice:
            assert pair(*get(voice + 0x84, 2)) == deadline
            assert get(voice + 0x1B4, 4) == (slice_start, 0, slice_start + beat // 8, 0)
        if self.playing and self.wave_first:
            start = slice_start * 22050 / beat
            end = start + 22050 / 8
            immediate = self.cue_frame if start <= self.cue_frame < end else int(start + 0.5)
            assert self.direct_reads == [immediate], self.direct_reads

        self.touch_event(0xA6 if self.pad_lifts_first else 0xC4)
        self.dispatching = True
        for end in (deadline - 1, deadline, deadline + 1):
            put(stack, 0)
            call(0x17B118, voice, self.master, end, 0)
            expected = [(deadline, slice_start * 22050 // beat, 22050 // 8)] if (
                end > deadline and wave_owns_voice and self.pad_lifts_first) else []
            assert self.commands == expected, (self.wave_first, self.playing, self.pad_lifts_first, self.commands)
        self.dispatching = False
        self.touch_event(0xC4 if self.pad_lifts_first else 0xA6)
        assert self.snapshot() == (0, (int(self.playing), 0))
        assert get(deck + 0x1C, 4) == (loop_start, 0, loop_start + beat, 0)


class QuantiseBoundary(QueuedOverlap):
    def __init__(self, tick, playing, synced, quantise):
        super().__init__(True, False, playing, False, 0)
        self.tick = tick
        self.slicer_quantise = quantise
        self.synced = synced

    def check(self, mode, _press_events):
        assert mode == 9
        quarter = beat // 4
        target = (self.tick + quarter - 1) // quarter * quarter if self.synced and self.slicer_quantise else self.tick
        assert self.launches == [target], (self.tick, self.synced, self.slicer_quantise, self.launches)
        assert pair(*get(voice + 0x84, 2)) == target
        if not self.playing:
            assert not self.direct_reads


class StoppedSlice(QueuedOverlap):
    def __init__(self, flux, early_lift):
        super().__init__(True, False, False, flux, 0)
        self.early_lift = early_lift

    def check(self, mode, _press_events):
        assert mode == 9
        quarter = beat // 4
        deadline = (clock + quarter - 1) // quarter * quarter
        assert self.tick < deadline
        assert self.launches == [deadline] and not self.direct_reads
        assert self.snapshot() == (1, (0, 1))
        assert pair(*get(voice + 0x84, 2)) == deadline
        if self.early_lift:
            self.touch_event(0xC4)
            assert self.tick < deadline
            assert self.snapshot() == (0, (0, 0))
        self.dispatching = True
        start = (2 * beat + quarter) * 22050 // beat
        for end in (deadline - 1, deadline, deadline + 1):
            put(stack, 0)
            call(0x17B118, voice, self.master, end, 0)
            expected = [(deadline, start, 22050 // 8)] if end > deadline and not self.early_lift else []
            assert self.commands == expected, (self.early_lift, end, self.commands)


if __name__ == "__main__":
    initialize_modes()
    saved_ticks = (6 * beat, 2 * beat + 5 * beat // 16)
    records = {start: create_restored_cue(0, start, start + beat) for start in saved_ticks}
    variants = [(wf, lift, playing, flux, saved_ticks[0])
                for wf, lift, playing, flux in product((False, True), repeat=4)]
    variants += [(True, lift, True, flux, saved_ticks[1]) for lift, flux in product((False, True), repeat=2)]
    quanta = (beat // 4, beat // 2, beat, 4 * beat)
    for (wf, lift, playing, flux, start), quantum in product(variants, quanta):
        record, seek, length = records[start]
        cue_frame = (seek * 44100 + time_per_beat) // (2 * time_per_beat)
        probe = QueuedOverlap(wf, lift, playing, flux, cue_frame)
        replay(9, playing, True, flux, True, quantum, 0, seek, length, 0xA6,
               restored_cue=record, clock_probe=probe, press=0xC2 if wf else 0xA4)
    print(f"{len(variants) * len(quanta)} archived quantised slice and saved-loop pad overlaps passed")
    boundary = (clock + beat // 4 - 1) // (beat // 4) * (beat // 4)
    cases = list(product((boundary - 1, boundary, boundary + 1), product((False, True), repeat=3), quanta))
    record, seek, length = records[saved_ticks[0]]
    for tick, (playing, synced, quantise), quantum in cases:
        replay(9, playing, synced, False, True, quantum, 0, seek, length, 0xA6,
               restored_cue=record, clock_probe=QuantiseBoundary(tick, playing, synced, quantise), press=0xC2)
    print(f"{len(cases)} archived Slicer Quantise boundary cases passed")
    stopped_cases = list(product((False, True), (False, True), quanta))
    for flux, early_lift, quantum in stopped_cases:
        replay(9, False, True, flux, True, quantum, 0, seek, length, 0xC4,
               restored_cue=record, clock_probe=StoppedSlice(flux, early_lift), press=0xC2)
    print(f"{len(stopped_cases)} archived stopped-deck Slice onset and lift cases passed")
