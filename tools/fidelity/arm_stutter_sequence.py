"""Replay TDJ1 fractional Stutter through its repeated renderer requests."""

from itertools import product

from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, get, message, pair, put, regs, root, stack, voice
from arm_native_stored_loop import create_restored_cue
from arm_slicer_contact_range import SliceRange
from arm_stored_loop_recall import call, replay, time_per_beat, write_pair
from arm_superslicer_row_ownership import initialize_modes


class StutterSequence(SliceRange):
    def __init__(self, divisor, columns, step, first_lifts, playing, flux):
        super().__init__(columns, first_lifts, playing, flux)
        self.divisor = divisor
        self.step = step
        self.dispatching = False
        self.deadline = None
        self.commands = []
        self.durations = []

    def intercept(self, cpu, address):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        lr = cpu.reg_read(UC_ARM_REG_LR)
        sp = cpu.reg_read(UC_ARM_REG_SP)
        if address == 0x51290 and not self.begun:
            handled = super().intercept(cpu, address)
            for column in range(16):
                start = 2 * beat + column % 8 * self.step
                record = self.region_records + column * 0x18
                write_pair(record, start * time_per_beat // beat)
                write_pair(record + 8, (start + self.step) * time_per_beat // beat)
            return handled
        if address == 0x32D996 and r0 == message and r1 == 0x3D:
            put(r2, 3 - self.divisor)
            cpu.reg_write(regs[0], 1)
        elif address == 0x1799B0:
            self.durations.clear()
            return super().intercept(cpu, address)
        elif address == 0x17778C:
            self.durations.append(get(sp + 0x80 + 0x1C)[0])
            return super().intercept(cpu, address)
        elif address in (0x179638, 0x179C52):
            # Keep the original group registration and the voice's loop state.
            return True
        elif address == 0x17C8B8:
            # Replace the event storage using the vector the native planner emitted.
            put(r0, r2, r3, root + 0xCD00)
        elif address in (0x18F5BE, 0x176CD0):
            # Use explicit lookahead intervals and capture their mixer commands.
            cpu.reg_write(regs[0], 0)
        elif address == 0x17B118 and self.dispatching:
            return True
        elif address == 0x173748 and self.dispatching and lr == 0x17B58F:
            assert self.deadline is None
            self.deadline = pair(r1, r2)
            return True
        elif address == 0x18F24A and self.dispatching:
            assert self.deadline is not None and get(r1 + 8)[0] == 0x7F
            self.commands.append((self.deadline, pair(*get(r1 + 36, 2)), pair(*get(r1 + 92, 2))))
            self.deadline = None
            cpu.reg_write(regs[0], 0)
        else:
            return super().intercept(cpu, address)
        cpu.reg_write(UC_ARM_REG_PC, lr)
        return True

    def check_dispatch(self, first, last):
        start = 2 * beat + min(first, last) * self.step
        count = abs(first - last) + 1
        source_frames_per_beat = 22050
        # The planner expands very short repeats to at least 650 source frames.
        # The registration path truncates the nominal group period before expanding it.
        event_step = self.step
        while event_step * source_frames_per_beat < 650 * beat * self.divisor:
            event_step *= 2
        period = count * self.step // self.divisor
        while period * source_frames_per_beat < 650 * beat * count:
            period *= 2
        nominal_length = event_step * source_frames_per_beat // (beat * self.divisor)
        assert len(self.durations) == count
        length = self.durations[0]
        assert nominal_length - 1 <= length <= nominal_length, (self.step, self.divisor, length, nominal_length)
        assert self.durations == [length] * count
        launch = pair(*get(voice + 0x84, 2))
        observed_period = pair(*get(voice + 0x5C, 2))
        assert launch > 0 and observed_period == period, (self.divisor, self.step, count, observed_period, period)
        assert pair(*get(voice + 0x64, 2)) == 0
        expected = [
            (launch + cycle * period + column * event_step // self.divisor,
             (start + column * self.step) * source_frames_per_beat // beat,
             length)
            for cycle in range(3) for column in range(count)
        ]
        self.dispatching = True
        for end in (period // 2, period, period + 1, period * 2, period * 3):
            put(stack, 0)
            call(0x17B118, voice, self.timing, launch + end, 0)
            assert self.deadline is None
            assert self.commands == [command for command in expected if command[0] < launch + end], (
                self.divisor, self.step, first, last, end, self.commands, expected)
        self.commands.clear()
        self.dispatching = False
        return period

    def check(self, mode, _press_events):
        assert mode == 9
        first, second = self.touch_index, self.second_column
        self.touch(0xC2, 42, second)
        group_period = self.check_dispatch(first, second)
        if self.first_lifts:
            self.touch(0xC4, 41, first)
            remaining, column = 42, second
        else:
            self.touch(0xC4, 42, second)
            remaining, column = 41, first
        single_period = self.check_dispatch(column, column)
        release = self.touch(0xC4, remaining, column)
        assert self.snapshot() == (0, (int(self.playing), 0))
        assert get(deck + 0x1C, 4) == (2 * beat, 0, 3 * beat, 0)
        assert release == ({"end slice voice"} if self.playing else {"stop voice"})
        return group_period, single_period


if __name__ == "__main__":
    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    shapes = [(1, 2, True), (1, 5, False), (5, 1, True), (7, 0, False)]
    cases = list(product((2, 3), shapes, (128, 256, 512), product((False, True), repeat=3)))
    cases.extend((divisor, shape, step, (True, True, True))
                 for divisor, step in ((2, 120), (2, 241), (2, 242), (3, 192), (3, 362), (3, 363))
                 for shape in shapes)
    for divisor, (first, second, first_lifts), step, (playing, flux, sync) in cases:
        probe = StutterSequence(divisor, (first, second), step, first_lifts, playing, flux)
        result = replay(9, playing, sync, flux, True, beat, 0, seek, length, 0xA6,
                        restored_cue=record, clock_probe=probe, press=0xC2)
        print(f"1/{divisor} step={step} columns={first},{second} playing={playing} flux={flux} sync={sync} "
              f"group={result[0]} ticks surviving={result[1]} ticks")
    print(f"{len(cases)} archived fractional Stutter cases passed through renderer dispatch")
