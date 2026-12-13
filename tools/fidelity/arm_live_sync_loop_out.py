"""Trace TDJ1 Loop Out after a live Sync clock takeover."""

from itertools import product
import json
from struct import unpack_from

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, get, pair, put, regs
from arm_live_sync_button import MIX_CLOCK
from arm_live_sync_loop import LoopedTakeover
from arm_rendered_live_sync import SOURCE_BPMS
from arm_scratch_release_cache import words
from compare_key_lock import ArchiveStretch, float_word, word_float

OUT = 0x183100


class TakeoverLoopOut(LoopedTakeover):
    def __init__(self, archive):
        super().__init__(archive)
        for address in (0x182ADC, 0x178BBC, 0x1790E8, 0x20C160, 0x18322C, 0x1810F0, 0x20C148):
            arm.hook_add(UC_HOOK_CODE, self.observe_exit, begin=address, end=address)
        self.exiting = False

    def observe_exit(self, cpu, address, _size, _unused):
        if not self.exiting:
            return
        _, _, tick_low, tick_high = (cpu.reg_read(reg) for reg in regs)
        sp = cpu.reg_read(UC_ARM_REG_SP)
        if address == 0x182ADC:
            cpu.reg_write(UC_ARM_REG_PC, 0x182B8D)
        elif address == 0x178BBC:
            self.exit_requests.append(("loop voice", pair(tick_low, tick_high),
                                       pair(*get(sp, 2)), pair(*get(sp + 8, 2))))
        elif address == 0x1790E8:
            self.exit_requests.append(("release voice", pair(tick_low, tick_high), pair(*get(sp, 2))))
        elif address == 0x20C160:
            self.exit_requests.append(("local clock query", pair(*get(tick_low, 2))))
        elif address == 0x18322C:
            self.exit_requests.append(("local clock result", cpu.reg_read(regs[0]), pair(*get(sp + 0x48, 2))))
        elif address in (0x1810F0, 0x20C148):
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def issue_request(self, selected, enabled):
        if self.flux:
            player = self.players[selected]
            press = self.layout[1]
            put(player + 0xF4, *words(press), *words(self.continuing), float_word(SOURCE_BPMS[selected]),
                0, 0, *words(4 * beat))
            arm.mem_write(player + 0xF1, b"\1")
        super().issue_request(selected, enabled)

    def run(self, selected, tempo, locked, running, parked):
        if not self.flux:
            return super().run(selected, tempo, locked, running, parked)
        self.parked = parked
        result = self.press(selected, (False, True), False, True, False, tempo, locked, running)
        clock_tick = pair(*get(MIX_CLOCK + 8, 2))
        assert clock_tick % (4 * beat) == self.continuing % (4 * beat), (result, clock_tick)
        return dict(result, clock_tick=clock_tick)

    def release(self, selected, tempo, locked, flux, offset, continuing, voice_loop):
        self.continuing = continuing
        result = self.measure_loop(selected, tempo, locked, flux)
        engine, press, _, _ = self.layout
        frame = press + offset
        bpm = SOURCE_BPMS[selected]
        player = self.players[selected]
        put(get(player)[0] + 0x18, get(0x7A2B70 + 0x18)[0])
        clock_tick = self.archive.allocate(8)
        self.archive.call(0x1737C8, clock_tick, MIX_CLOCK, *words(frame))
        current_tick = pair(*get(clock_tick, 2))
        put(MIX_CLOCK + 0x24, *words(frame))
        source = self.high - 512
        put(engine + 0x1C20 + selected * 8, *words(source))
        put(engine + 0x3C20 + selected * 8, *words(frame))
        flux_clock = get(player + 0xF4, 9)
        arm.mem_write(self.voices[selected] + 0x144, bytes((voice_loop,)))
        self.exit_requests = []
        self.descriptors.clear()
        self.retirements.clear()
        self.exiting = self.recording = True
        try:
            self.archive.call(OUT, player, MIX_CLOCK, *words(current_tick), stack_args=(0,))
        finally:
            self.exiting = self.recording = False
        assert arm.mem_read(player + 0x14, 3) == bytes((1, 0, flux))
        descriptors = [
            (pair(*words_from(command, 0x14)) - frame, pair(*words_from(command, 0x24)),
             word_float(words_from(command, 0x7C, 1)[0]))
            for command in self.descriptors
        ]
        release = self.exit_requests[-1]
        assert release[0] == "release voice", self.exit_requests
        if flux:
            assert self.exit_requests[-2] == ("local clock result", 1, release[2]), self.exit_requests
            assert release[2] > continuing, self.exit_requests
            if voice_loop:
                deadline, frame_start, rate = descriptors[0]
                expected_frame = release[2] * 44100 * 60 / (beat * bpm)
                assert 510 <= deadline <= 540 and rate == 1, descriptors
                assert abs(frame_start - expected_frame) <= 1.5, (frame_start, expected_frame)
            else:
                assert not descriptors, descriptors
        return dict(deck=selected, tempo=tempo, flux=flux, key_lock=locked, initial=result["clock_tick"],
                    exit_output_frame=frame, exit_clock_tick=current_tick, audible_frame=source,
                    continuing_tick=continuing, flux_clock=flux_clock, voice_loop=voice_loop, requests=self.exit_requests,
                    descriptors=descriptors)


def words_from(data, offset, count=2):
    return unpack_from(f"<{count}I", data, offset)


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = TakeoverLoopOut(archive)
        for values in product((0, 1), (96, 150), (False, True), (False, True),
                              (2048, 8192), (8 * beat + beat // 2, 11 * beat + beat // 4), (False, True)):
            print(json.dumps(replay.release(*values)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
