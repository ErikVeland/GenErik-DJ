"""Replay the archived tempo change on a held fractional Stutter group."""

from itertools import product
import json
from struct import iter_unpack, unpack
from subprocess import run
import sys

from unicorn import UC_HOOK_MEM_WRITE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, beat, deck, get, pair, put, regs, root, stack, voice
from arm_stored_loop_recall import call, replay
from arm_stutter_sequence import StutterSequence, create_restored_cue, initialize_modes
from compare_key_lock import float_word


class TempoChange(StutterSequence):
    def __init__(self, old_bpm, new_bpm, divisor, columns, step, elapsed, *, capture_audio=False, release_first=False):
        super().__init__(divisor, (1, columns), step, False, True, False)
        self.old_bpm, self.new_bpm = old_bpm, new_bpm
        self.elapsed = elapsed
        self.editing = False
        self.retirements = []
        self.plans = []
        self.deadline_frames = []
        self.voice_windows = []
        self.capture_audio = capture_audio
        self.release_first = release_first
        self.descriptors = []
        self.direct_descriptors = []
        self.renderer_report = None
        self.loop_states = []
        self.loop_writes = []

    def capture_loop_state(self):
        self.loop_states.append((get(deck + 0x14)[0] >> 8 & 255,
                                 *(pair(*get(deck + offset, 2)) for offset in (0x1C, 0x24))))

    def capture_loop_write(self, cpu, _access, _address, _size, value, _context):
        self.loop_writes.append((cpu.reg_read(UC_ARM_REG_PC), value))

    def intercept(self, cpu, address):
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        lr = cpu.reg_read(UC_ARM_REG_LR)
        if address == 0x51290 and not self.begun:
            if self.release_first:
                self.capture_loop_state()
            result = super().intercept(cpu, address)
            put(self.master, 320000, 0, 0, 0, float_word(self.old_bpm))
            put(voice + 0x124, float_word(self.old_bpm / 120))
            if self.capture_audio:
                put(voice + 0xFC, float_word(1))
            return result
        if address == 0x173830:
            return True
        if self.renderer_report is not None and address in (0x18F6F2, 0x18E3B0):
            if address == 0x18F6F2:
                put(r2, self.renderer_report, 0)
                cpu.reg_write(regs[0], int(self.renderer_report != 0))
            else:
                self.retirements.append(pair(r1, r2))
            cpu.reg_write(UC_ARM_REG_PC, lr)
            return True
        if address == 0x173748 and self.dispatching and lr == 0x17B58F:
            self.deadline_frames.append((r0, pair(r1, r2)))
        if address == 0x18F24A:
            if self.dispatching:
                self.voice_windows.append(tuple(pair(*get(r1 + offset, 2)) for offset in (0x14, 0x1C)))
            if self.capture_audio:
                destination = self.descriptors if self.dispatching else self.direct_descriptors
                destination.append(bytes(cpu.mem_read(r1, 0x84)).hex())
        if self.editing:
            if address == 0x1771A8:
                self.plans.append(r2)
                self.durations.clear()
            elif address in (0x33164A, 0x3316A2, 0x3316FC, 0x176450, 0x18E3B0, 0x5D01CC):
                # Supply the source grid and a renderer position at the requested edit tick.
                if address == 0x33164A:
                    cpu.reg_write(regs[0], 1)
                elif address == 0x3316A2:
                    cpu.reg_write(regs[0], float_word(120))
                elif address == 0x3316FC:
                    cpu.reg_write(regs[0], 0)
                    cpu.reg_write(regs[1], 0)
                elif address == 0x176450:
                    put(r3, self.elapsed, 0)
                elif address == 0x18E3B0:
                    self.retirements.append(pair(r1, r2))
                cpu.reg_write(UC_ARM_REG_PC, lr)
                return True
        return super().intercept(cpu, address)

    def schedule(self, clock, end):
        self.commands.clear()
        self.deadline_frames.clear()
        self.voice_windows.clear()
        self.descriptors.clear()
        self.dispatching = True
        put(stack, 0)
        call(0x17B118, voice, clock, end, 0)
        self.dispatching = False
        assert self.deadline is None
        assert self.deadline_frames == [(clock, tick) for tick, _, _ in self.commands]
        assert len(self.commands) == len(self.voice_windows)
        return [(tick, start, source, duration, stop)
                for (tick, source, duration), (start, stop) in zip(self.commands, self.voice_windows)]

    @staticmethod
    def frame(clock, tick):
        call(0x173748, clock, tick, 0)
        return pair(*(arm.reg_read(reg) for reg in regs[:2]))

    def direct_voice_poll(self):
        previous = bytes(arm.mem_read(voice, 0x220))
        assert get(voice + 0x100)[0] & 255 == 1
        # Track the continuation flag as the renderer reports an advancing, unchanged or absent cursor.
        transitions = []
        for second in (46064, 46000, 0):
            arm.mem_write(voice, previous)
            arm.mem_write(voice + 0x10C, b"\1")
            put(voice + 0x110, 46000, 0)
            self.retirements.clear()
            self.renderer_report = second
            call(0x17AF2A, voice)
            transitions.append((second, get(voice + 0x100)[0] & 255, len(self.retirements)))
        self.renderer_report = None
        self.retirements.clear()
        arm.mem_write(voice, previous)
        assert transitions == [(46064, 1, 0), (46000, 0, 1), (0, 0, 0)]
        return transitions

    def check(self, mode, _):
        assert mode == 9
        if self.release_first:
            self.capture_loop_state()
        self.touch(0xC2, 42, self.second_column)
        if self.release_first:
            self.capture_loop_state()
            self.touch(0xC4, 41, 1)
            self.capture_loop_state()
        if self.capture_audio:
            put(voice + 0xFC, float_word(1))
        old_clock, new_clock = self.master, root + 0x9A00
        launch = pair(*get(voice + 0x84, 2))
        period = pair(*get(voice + 0x5C, 2))
        assert launch > 0 and period > 0
        launch_frame = self.frame(old_clock, launch)
        before_lengths = self.durations[:]
        edit_tick = launch + self.elapsed
        edit_frame = self.frame(old_clock, edit_tick)
        put(stack, 0)
        call(0x173838, new_clock, old_clock, float_word(self.new_bpm), edit_frame)
        assert abs(self.frame(new_clock, edit_tick) - edit_frame) <= 8
        end = edit_tick + 3 * period
        before = self.schedule(old_clock, end)
        before_descriptors = self.descriptors[:]

        arm.mem_write(voice + 0x118, b"\1")
        arm.mem_write(voice + 0x4C, b"\1")
        if self.capture_audio:
            controller_state = [(address, bytes(arm.mem_read(address, count)).hex()) for address, count in (
                (deck + 0x14, 0x18), (voice + 0x30, 0xD0), (voice + 0x10C, 0xB8), (root + 0xC800, 0x500))]
        self.editing = True
        put(stack, 0)
        call(0x182020, deck, old_clock, new_clock, edit_tick)
        self.editing = False
        assert self.plans == [float_word(self.new_bpm)] and not self.retirements
        assert pair(*get(voice + 0x84, 2)) == launch
        assert pair(*get(voice + 0x5C, 2)) == period
        assert unpack("<f", arm.mem_read(voice + 0x124, 4))[0] == self.new_bpm / 120
        after_schedule = self.schedule(new_clock, end)
        after = [command for command in after_schedule if command[0] >= edit_tick]
        assert after and all(start < stop for _, start, _, _, stop in after)
        overlaps = sum(stop > next_start for (_, _, _, _, stop), (_, next_start, _, _, _) in zip(after, after[1:]))
        if self.capture_audio:
            next_refresh = pair(*get(voice + 0x94, 2)) << 14
            return dict(old_bpm=self.old_bpm, new_bpm=self.new_bpm, edit_frame=edit_frame, launch_frame=launch_frame,
                        before=[(command[0], descriptor) for command, descriptor in zip(before, before_descriptors)],
                        after=[(command[0], descriptor) for command, descriptor in zip(after_schedule, self.descriptors)
                               if command[0] >= edit_tick], edit_tick=edit_tick, period=period,
                        next_refresh=next_refresh, direct=self.direct_descriptors, controller_state=controller_state,
                        direct_voice_poll=self.direct_voice_poll(), gesture_loop_states=self.loop_states,
                        gesture_loop_writes=self.loop_writes)
        return dict(old_bpm=self.old_bpm, new_bpm=self.new_bpm, divisor=self.divisor,
                    columns=self.second_column, step=self.step, edit_tick=edit_tick, edit_frame=edit_frame,
                    period=period, launch=launch, launch_frame=launch_frame,
                    before_lengths=before_lengths, after_lengths=self.durations,
                    before=[command for command in before if command[0] >= edit_tick],
                    after=after, overlapping_requests=overlaps)


def compare_native(probe, plan):
    launch, edit = plan["launch_frame"], plan["edit_frame"]
    offsets = [(frame - launch, source) for _, frame, source, _, _ in plan["after"]]
    assert offsets
    frames = offsets[-1][0] + 32
    old_speed, speed = (plan[name] / 120 for name in ("old_bpm", "new_bpm"))
    arguments = (plan["divisor"], plan["columns"], plan["step"], 16, frames, old_speed, 2, 1, edit - launch, speed)
    result = run([probe, *map(str, arguments)], check=True, capture_output=True)
    pcm = tuple(iter_unpack("<4f", result.stdout))
    assert len(pcm) == frames and all(master > 0 and cue > 0 for _, master, _, cue in pcm)
    positions = [(int(frame), float(source)) for frame, source, _ in
                 (line.split() for line in result.stderr.decode().splitlines())]
    after = [(index, source, next((frame, position) for frame, position in positions if frame >= index + 3))
             for index, source in offsets]
    errors = [abs(position - (source + (frame - index) * speed)) for index, source, (frame, position) in after]
    plan.update(native_pcm_frames=frames, compared_boundaries=len(errors),
                different_landings=sum(error > 4 for error in errors), max_source_error=max(errors))
    return plan


if __name__ == "__main__":
    initialize_modes()
    record, start, length = create_restored_cue(0, 6 * beat, 7 * beat)
    if sys.argv[2:3] in (["--voices"], ["--release-voices"], ["--release-open-track-voices"]):
        mode = sys.argv[2]
        probe = TempoChange(*map(int, sys.argv[3:]), capture_audio=True, release_first=mode != "--voices")
        hook = arm.hook_add(UC_HOOK_MEM_WRITE, probe.capture_loop_write, begin=deck + 0x15, end=deck + 0x15)
        try:
            result = replay(9, True, True, False, mode != "--release-open-track-voices",
                            beat, 0, start, length, 0xA6, restored_cue=record, clock_probe=probe, press=0xC2)
        finally:
            arm.hook_del(hook)
        print(json.dumps(result))
        sys.exit(0)
    for tempos, divisor, columns, step, elapsed in product(
            ((90, 150), (150, 90), (120, 150), (120, 90)), (2, 3), (2, 5), (256, 512), (10, 100, 240)):
        probe = TempoChange(*tempos, divisor, columns, step, elapsed)
        result = replay(9, True, True, False, True, beat, 0, start, length, 0xA6,
                        restored_cue=record, clock_probe=probe, press=0xC2)
        if len(sys.argv) > 2:
            result = compare_native(sys.argv[2], result)
        print(json.dumps(result), flush=True)
