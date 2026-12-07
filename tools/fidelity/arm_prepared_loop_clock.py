"""Replay TDJ1 prepared-loop Play and pad lift through the archived clock math."""

from collections import Counter
from itertools import product

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, get, message, pair, put, regs, root, voice
from arm_native_stored_loop import create_restored_cue
from arm_stored_loop_recall import call, clock, old_end, old_start, output, replay, time_per_beat, write_pair

engine = 0x1080000
arm.mem_map(engine, 0x10000)
master = root + 0xA98
tempo = 0x42F00000  # 120 BPM
frames_per_beat = 22050
release_beat = clock + beat // 8
clock_helpers = {
    0x173830, 0x174BC8, 0x1790E8, 0x1791E0, 0x179638, 0x17C662, 0x180558, 0x1810F0,
    0x183100, 0x20C0BA, 0x20C158, 0x20C160, 0x33164A,
}


class PreparedLoopClock:
    def __init__(self, mode, start, length, fraction, audible, seeded, promote, flux, release):
        self.mode = mode
        self.start = start
        self.length = length
        self.fraction = fraction
        self.audible = audible
        self.seeded = seeded
        self.promote = promote
        self.flux = flux
        self.release = release
        self.stage = "press"
        self.effects = []

    def intercept(self, cpu, address):
        if self.stage == "press" or address not in clock_helpers:
            return False
        if address in (0x173830, 0x20C160):
            return True
        sp = cpu.reg_read(UC_ARM_REG_SP)
        if address == 0x20C0BA:
            self.effects.append(("set clock", pair(*get(sp, 2))))
            return True
        if address == 0x20C158:
            self.effects.append(("clear expiry",))
            return True
        if address in (0x180558, 0x183100):
            self.effects.append(("release Flux" if address == 0x180558 else "exit loop",))
            return True
        if address in (0x1790E8, 0x1791E0, 0x179638):
            r2, r3 = (cpu.reg_read(register) for register in regs[2:])
            if address == 0x179638:
                bounds = (pair(*get(sp, 2)), pair(*get(sp + 8, 2)))
                self.effects.append(("resume loop", pair(r2, r3), bounds, pair(*get(sp + 16, 2))))
            else:
                self.effects.append(("resume unlooped", pair(r2, r3), pair(*get(sp, 2))))
        elif address in (0x174BC8, 0x17C662, 0x33164A):
            values = {0x174BC8: tempo, 0x17C662: 0x3F800000, 0x33164A: 0}
            cpu.reg_write(regs[0], values[address])
        elif address != 0x1810F0:
            return False
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))
        return True

    def check(self, mode, press_events):
        ordinary = self.mode in (1, 2)
        cue_start = round(self.start * beat / time_per_beat)
        cue_span = round(self.length * beat / time_per_beat)
        expected_mode = 2 if ordinary else 9 if cue_span == beat else 6
        assert mode == expected_mode
        bounds = (old_start, old_end) if ordinary else (cue_start, cue_start + cue_span)
        assert ("preview loop", clock, *bounds) in press_events
        assert arm.mem_read(deck + 0x15, 1)[0] == 1
        assert (pair(*get(deck + 0x1C, 2)), pair(*get(deck + 0x24, 2))) == bounds

        # Model a renderer at a chosen point inside the loop on a 120 BPM grid.
        # The archive reads this position from its normal per-track slot at 0x18f176.
        arm.mem_write(engine, bytes(0x10000))
        put(master + 0x10, tempo)
        put(voice + 4, 1)
        put(voice + 0x1C4, master, engine)
        arm.mem_write(voice + 0x4C, bytes((self.audible,)))
        arm.mem_write(voice + 0x58, b"\1")
        write_pair(voice + 0x50, bounds[1])
        rendered_beat = bounds[0] + (bounds[1] - bounds[0]) * self.fraction // 4
        write_pair(engine + 0x1C20, round(rendered_beat * frames_per_beat / beat))

        phase = cue_start
        expiry = clock + 100 if self.seeded else 0
        if self.seeded:
            arm.mem_write(deck + 0xF1, b"\1")
            write_pair(deck + 0xF4, clock * frames_per_beat // beat)
            write_pair(deck + 0xFC, phase)
            put(deck + 0x104, tempo)
            write_pair(deck + 0x108, expiry)
            write_pair(deck + 0x110, clock)

        self.stage = "play"
        valid = self.seeded
        if self.promote:
            call(0x4CED8, root, 1, 0, 0)
            assert arm.mem_read(deck + 0xC1, 2) == b"\1\0"
            if mode == 9 and self.audible:
                expected = ("clear expiry",) if self.seeded else ("set clock", rendered_beat)
                assert self.effects == [expected], self.effects
                if not self.seeded:
                    phase = rendered_beat
                valid = True
                expiry = 0
            else:
                assert not self.effects, self.effects
        assert arm.mem_read(deck + 0xF1, 1)[0] == valid
        if valid:
            assert pair(*get(deck + 0xFC, 2)) == phase
            assert pair(*get(deck + 0x108, 2)) == expiry

        self.effects.clear()
        self.stage = "release"
        put(root + 0x8EC, master)
        write_pair(root + 0x804, release_beat)
        put(message, self.release)
        call(0x51290, root, message, 0, output)
        assert (pair(*get(deck + 0x1C, 2)), pair(*get(deck + 0x24, 2))) == bounds
        if not self.flux or mode == 9 and self.release == 0xA8:
            assert not self.effects, self.effects
            assert arm.mem_read(deck + 0x15, 1)[0] == 1
            return "lift preserves preview"
        if ordinary:
            assert self.effects[0] == ("exit loop",), self.effects
            assert arm.mem_read(deck + 0x15, 1)[0] == 0
            return "Flux lift exits old loop"
        assert arm.mem_read(deck + 0x15, 1)[0] == 1
        expired = expiry != 0 and expiry < release_beat
        assert arm.mem_read(deck + 0xF1, 1)[0] == (valid and not expired)
        if not valid:
            assert self.effects == [("release Flux",)], self.effects
            return "Flux lift without a continuing clock"
        if self.audible and self.promote:
            assert self.effects[0] == ("release Flux",), self.effects
            assert self.effects[1][:3] == ("resume loop", release_beat, bounds), self.effects
            # At unity rate this interval can round to either adjacent grid tick.
            actual = self.effects[1][3]
            assert abs(actual - (phase + release_beat - clock)) <= 1, (actual, phase)
            if expired:
                return "Flux lift uses the expiring clock for its final phase"
            return "Flux lift resumes within saved loop"
        assert self.effects == [("release Flux",)], self.effects
        return "Flux lift updates the cursor without restarting the voice"


if __name__ == "__main__":
    counts = Counter()
    for duration in (beat, 18 * beat):
        record, start, length = create_restored_cue(0, 4 * beat, 4 * beat + duration)
        for mode, sync, flux, audible, seeded, promote, release, fraction in product(
            (1, 2, 6, 9), (False, True), (False, True), (False, True), (False, True), (False, True),
            (0xA6, 0xA8), (1, 2, 3),
        ):
            probe = PreparedLoopClock(mode, start, length, fraction, audible, seeded, promote, flux, release)
            try:
                outcome = replay(mode, False, sync, flux, True, beat, 0, start, length, release,
                                 restored_cue=record, clock_probe=probe)
            except Exception:
                print(f"duration={duration} mode={mode} sync={sync} flux={flux} audible={audible} "
                      f"seeded={seeded} promote={promote} release={release:#x} fraction={fraction}/4 "
                      f"stage={probe.stage}")
                raise
            counts[outcome] += 1
    print(f"{counts.total()} prepared-loop clock and lift cases passed.")
    for name, count in sorted(counts.items()):
        print(f"{count:4} {name}")
