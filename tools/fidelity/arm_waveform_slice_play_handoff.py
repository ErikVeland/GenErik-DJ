"""Replay Play and lift during a quantised waveform audition on a stopped TDJ1 deck."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, get, pair, put, regs, root, stack, voice
from arm_native_stored_loop import create_restored_cue
from arm_queued_slice_pad_overlap import QueuedOverlap
from arm_stored_loop_recall import call, replay, write_pair
from arm_superslicer_row_ownership import initialize_modes


class PlayDuringSlice(QueuedOverlap):
    def __init__(self, flux, entered, lift):
        super().__init__(True, False, False, flux, 0)
        self.entered = entered
        self.lift = lift
        self.phase = "touch"
        self.replacement = []

    def intercept(self, cpu, address):
        if self.phase == "play" and address == 0x176450:
            # Supply the sampled position at Play for the clock snapshot.
            report = 2 * beat + beat // 4 + 80 if self.entered else 2 * beat
            write_pair(cpu.reg_read(regs[3]), report)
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
        before = tuple(get(deck + offset, 2) for offset in (0x3C, 0x44, 0xDC))
        self.phase = "play"
        call(0x4CED8, root, 1, 0, 0)
        assert self.snapshot() == (1, (1, 0))
        assert tuple(get(deck + offset, 2) for offset in (0x3C, 0x44, 0xDC)) == before
        assert pair(*get(voice + 0x84, 2)) == deadline
        assert self.launches == [deadline] and not self.direct_reads
        assert not self.replacement
        assert arm.mem_read(deck + 0xF1, 1)[0] == 1
        if self.lift:
            self.phase = "lift"
            self.touch_event(0xC4)
            assert self.snapshot() == (0, (1, 0))
            (route, tick, (lower, upper, source)), = self.replacement
            assert route == 0x179638 and tick == self.tick
            assert (lower, upper) == (2 * beat, 3 * beat) and lower <= source < upper
            assert arm.mem_read(deck + 0xF1, 1)[0] == self.flux
        assert get(deck + 0x1C, 4) == (2 * beat, 0, 3 * beat, 0)
        assert self.dispatch_until(max(deadline, self.tick) + 1) == ([] if self.entered or self.lift else [entry])


if __name__ == "__main__":
    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    options = list(product((False, True), (False, True), (False, True), (beat // 4, beat // 2, beat, 4 * beat)))
    for flux, entered, lift, quantum in options:
        replay(9, False, True, flux, True, quantum, 0, seek, length, 0xC4, restored_cue=record,
               clock_probe=PlayDuringSlice(flux, entered, lift), press=0xC2)
    print(f"{len(options)} archived Play and lift comparisons during stopped waveform audition passed")
