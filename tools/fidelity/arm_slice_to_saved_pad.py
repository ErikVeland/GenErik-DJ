"""Follow a stopped waveform slice through replacement and saved-pad lift."""

from itertools import product

from arm_hotcue_launch import arm, beat, deck, get, pair, put, regs, stack, voice
from arm_native_stored_loop import create_restored_cue
from arm_queued_slice_pad_overlap import QueuedOverlap
from arm_stored_loop_recall import call, replay
from arm_superslicer_row_ownership import initialize_modes


class SliceToSavedPad(QueuedOverlap):
    def __init__(self, flux, reached_deadline):
        super().__init__(True, True, False, flux, 0)
        self.reached_deadline = reached_deadline
        self.stops = []
        self.cleared = []
        self.parks = []

    def intercept(self, cpu, address):
        if address == 0x51290 and not self.begun:
            # Prepare deck loop bounds while the voice flag remains clear.
            arm.mem_write(deck + 0x15, b"\x01")
        elif address == 0x17A906:
            self.stops.append(arm.mem_read(voice + 0x144, 1)[0])
        elif address == 0x17A95E:
            self.cleared.append(arm.mem_read(voice + 0x144, 1)[0])
        elif address == 0x17FE44:
            self.parks.append(pair(*get(cpu.reg_read(regs[1]), 2)))
        return super().intercept(cpu, address)

    def check(self, mode, _):
        assert mode == 9
        assert arm.mem_read(voice + 0x144, 1) == b"\x01"
        assert self.snapshot() == (1, (0, 1))
        deadline, = self.launches
        assert deadline > self.tick
        if self.reached_deadline:
            self.dispatching = True
            put(stack, 0)
            call(0x17B118, voice, self.master, deadline + 1, 0)
            assert self.commands
            self.dispatching = False
            self.tick = deadline + 1

        self.touch_event(0xA4)
        assert self.stops == [1] and self.cleared == [0], (self.stops, self.cleared)
        assert arm.mem_read(voice + 0x144, 1) == b"\0"
        assert self.snapshot() == (0, (0, 1))
        assert get(deck + 0x1C, 4) == (6 * beat, 0, 7 * beat, 0)

        self.touch_event(0xA6)
        assert len(self.parks) == 1, self.parks
        assert self.stops == [1, 0] and self.cleared == [0, 0], (self.stops, self.cleared)
        assert self.snapshot() == (0, (0, 0))
        assert self.parks[0] == pair(*get(deck + 0x44, 2))
        assert get(deck + 0x1C, 4) == (6 * beat, 0, 7 * beat, 0)
        return self.parks[0]


if __name__ == "__main__":
    initialize_modes()
    count = 0
    for offset in (0, 300):
        start = 6 * beat + offset
        record, cue, length = create_restored_cue(0, start, start + beat)
        for flux, reached, quantum in product((False, True), (False, True), (beat // 4, beat // 2, beat, 4 * beat)):
            probe = SliceToSavedPad(flux, reached)
            parked = replay(9, False, True, flux, False, quantum, 0, cue, length, 0xA6,
                            restored_cue=record, clock_probe=probe, press=0xC2)
            assert parked == cue, (parked, cue)
            print(f"{offset=} {flux=} {reached=} {quantum=} cleared prior loop flag and parked at {parked}")
            count += 1
    print(f"{count} archived waveform-to-pad replacement and lift cases passed")
