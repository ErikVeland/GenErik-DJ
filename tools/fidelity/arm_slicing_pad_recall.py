"""Replay saved-loop spans and pad lifts in TDJ1's stopped slicing states."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, get, message, pair, put, regs, root, voice
from arm_native_stored_loop import create_restored_cue
from arm_stored_loop_recall import call, clock, controller, output, replay, time_per_beat, write_pair


class SlicingPadRecall:
    def __init__(self, cue_start, cue_time, span, release, promote):
        self.cue_start = cue_start
        self.cue_time = cue_time
        self.span = span
        self.release = release
        self.promote = promote
        self.parked = False
        self.slice_regions = []

    def intercept(self, cpu, address):
        if address == 0x36ED0:
            # A settled Stop clears this flag even if the deck still has loop bounds.
            arm.mem_write(voice + 0x144, b"\0")
        elif address == 0x17FE44:
            self.parked = True
        elif address == 0x34DE0:
            # Provide the controller's two arrays of eight writable region records.
            bank = output + 0x300
            records = output + 0x380
            active = [records + index * 0x18 for index in range(16)]
            put(controller + 0x5C, bank)
            put(controller + 0x6C, bank + 0x20)
            put(bank, *active)
            self.slice_regions = active[8:]
            assert get(cpu.reg_read(UC_ARM_REG_SP) + 8)[0] == 8
            return True
        elif address == 0x17A9B8:
            # Convert the region span on the fixture's fixed 120 BPM grid.
            dest, _, low, high = (cpu.reg_read(reg) for reg in regs)
            write_pair(dest, pair(low, high) * time_per_beat // beat)
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
            return True
        return False

    def check(self, mode, events):
        step = min(self.span, beat)
        start = ((2 * self.cue_start + step) // (2 * step)) * step
        end = start + self.span
        slicing = 2007 <= self.span <= 65945
        assert mode == (9 if slicing else 6)
        assert bool(self.slice_regions) == slicing
        stride = self.span // 8
        for index, region in enumerate(self.slice_regions):
            expected = (start + index * stride) * time_per_beat / beat
            actual_start = pair(*get(region, 2))
            actual_end = pair(*get(region + 8, 2))
            assert abs(actual_start - expected) <= 1, (index, actual_start, expected)
            assert actual_end - actual_start == stride * time_per_beat // beat
            assert arm.mem_read(region + 0x10, 1) == b"\1"
        assert ("voice loop", start, end) in events
        assert ("preview loop", clock, start, end) in events
        assert pair(*get(deck + 0x44, 2)) == self.cue_time
        assert arm.mem_read(deck + 0xC1, 2) == b"\0\1"
        if self.promote:
            assert arm.mem_read(voice + 0x4C, 1) == b"\0"
            positions = tuple(get(deck + offset, 2) for offset in (0x3C, 0x44, 0xDC))
            call(0x4CED8, root, 1, 0, 0)
            assert arm.mem_read(deck + 0xC1, 2) == b"\1\0"
            assert tuple(get(deck + offset, 2) for offset in (0x3C, 0x44, 0xDC)) == positions
            assert arm.mem_read(deck + 0xF1, 1) == b"\0"

        put(message, self.release)
        call(0x51290, root, message, 0, output)
        ignores_lift = slicing and self.release == 0xA8
        parks = not self.promote and not ignores_lift
        assert self.parked == parks
        assert arm.mem_read(deck + 0xC1, 2) == bytes((self.promote, not self.promote and ignores_lift))
        assert get(controller + 0xD8)[0] == (0 if ignores_lift else 0xFFFFFFFF)
        assert pair(*get(deck + 0x44, 2)) == self.cue_time
        assert (pair(*get(deck + 0x1C, 2)), pair(*get(deck + 0x24, 2))) == (start, end)
        assert arm.mem_read(deck + 0x15, 1) == b"\1"


if __name__ == "__main__":
    count = 0
    for anchor, span in product((4 * beat, 4 * beat + beat // 4, 5 * beat - beat // 8),
                                (2006, 2007, 2008, 2048, 4096, 4103, 65944, 65945, 65946)):
        record, time, length = create_restored_cue(0, anchor, anchor + span)
        for mode, sync, flux, release, promote in product(
            (6, 9), (False, True), (False, True), (0xA6, 0xA8), (False, True),
        ):
            probe = SlicingPadRecall(anchor, time, span, release, promote)
            replay(mode, False, sync, flux, True, beat, 0, time, length, release,
                   restored_cue=record, clock_probe=probe)
            count += 1
    print(f"{count} archived stopped slicing span, Play and release cases passed")
