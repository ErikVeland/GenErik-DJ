"""Replay TDJ1 ordinary Loop On and Loop Out under a shared Sync clock."""

from itertools import product
import json
import sys

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, get, pair, put, sentinel
from arm_key_lock_cache import CHUNK_FRAMES
from arm_live_sync_button import MIX_CLOCK
from arm_live_sync_clock import SyncClock
from arm_live_sync_loop_out import OUT, TakeoverLoopOut, words_from
from arm_rendered_live_sync import SOURCE_BPMS
from arm_scratch_release_cache import TAG, words
from compare_key_lock import ArchiveStretch, word_float


LOOP_LENGTHS = (beat // 2, 0x998, 0x999, beat, 2 * beat)


class OrdinaryLoopOut(TakeoverLoopOut):
    def __init__(self, archive):
        super().__init__(archive)
        arm.hook_add(UC_HOOK_CODE, self.capture_projection, begin=0x183364, end=0x183364)
        arm.hook_add(UC_HOOK_CODE, self.finish_tablet_release, begin=0x2CBBE, end=0x2CBBE)
        self.tablet = False
        self.dispatching_tablet = False

    def message_input(self, cpu, address, size, data):
        if not self.dispatching_tablet:
            super().message_input(cpu, address, size, data)

    def finish_tablet_release(self, cpu, _address, _size, _unused):
        assert self.tablet and self.exiting
        # Audio dispatch has returned. Leave the UIKit reply outside this fixture.
        cpu.reg_write(UC_ARM_REG_PC, sentinel)

    def tablet_release(self, player, tick):
        allocate = self.archive.allocate
        controller, message, context, reply = (allocate(size) for size in (0x400, 0xCC, 12, 0xCC))
        put(controller, player)
        put(controller + 8, 2, 1)
        put(context, MIX_CLOCK, *words(tick))
        self.archive.call(0x32D2E2, message, 0x96)
        self.archive.call(0x32D2D0, reply)
        self.dispatching_tablet = True
        try:
            self.archive.call(0x2A710, controller, message, context, reply)
        finally:
            self.dispatching_tablet = False

    def capture_projection(self, cpu, _address, _size, _unused):
        if self.exiting:
            self.projected_tick = pair(*get(cpu.reg_read(UC_ARM_REG_SP) + 0x48, 2))

    def toggle(self, player, tick, enabled):
        self.projected_tick = None
        self.exit_requests = []
        self.descriptors.clear()
        self.retirements.clear()
        self.exiting = self.recording = True
        try:
            if self.tablet and not enabled:
                self.tablet_release(player, tick)
            else:
                self.archive.call(OUT, player, MIX_CLOCK, *words(tick), stack_args=(int(enabled),))
        finally:
            self.exiting = self.recording = False

    def issue_request(self, selected, enabled):
        player = self.players[selected]
        put(player + 4, MIX_CLOCK)
        put(player + 0x1C, *words(2 * beat), *words(self.loop_end))
        # Exercise native Loop On with the ordinary voice. The slice flag stays clear.
        self.toggle(player, 4 * beat, True)
        assert len(self.exit_requests) == 1 and self.exit_requests[0][0] == "loop voice"
        assert self.exit_requests[0][2:] == (2 * beat, self.loop_end)
        assert self.descriptors
        self.loop_on_tick = self.exit_requests[0][1]
        self.descriptors.clear()
        self.retirements.clear()
        self.recording = True
        SyncClock.issue_request(self, selected, enabled)

    def replay(self, selected, tempo, locked, loop_length, offset, block=128):
        self.loop_end = 2 * beat + loop_length
        self.parked = 9000
        self.press(selected, (False, True), False, True, False, tempo, locked, True)
        player, voice = self.players[selected], self.voices[selected]
        engine, press, _, replacements = self.layout
        self.consume(engine, selected, press)
        assert arm.mem_read(player + 0x14, 3) == b"\1\1\0"
        assert arm.mem_read(voice + 0x58, 2) == b"\1\1"
        assert not arm.mem_read(voice + 0x144, 1)[0] and not arm.mem_read(player + 0xF1, 1)[0]

        frame = press + offset
        output_tick = self.archive.allocate(8)
        put(get(player)[0] + 0x18, get(0x7A2B70 + 0x18)[0])
        self.archive.call(0x1737C8, output_tick, MIX_CLOCK, *words(frame))
        tick = pair(*get(output_tick, 2))
        put(MIX_CLOCK + 0x24, *words(frame))
        self.toggle(player, tick, False)

        assert arm.mem_read(player + 0x14, 3) == b"\1\0\0"
        assert arm.mem_read(voice + 0x58, 2) == b"\0\0"
        (label, cut_tick, source_tick), = self.exit_requests
        assert label == "release voice" and 0 <= cut_tick - tick < beat and cut_tick % beat == 0
        assert self.projected_tick is not None
        # The release branch rounds down for spans through 0x998 ticks and up for longer spans.
        bias = beat - 1 if loop_length > 0x998 else 0
        assert source_tick == (self.projected_tick + bias) // beat * beat
        first = self.descriptors[0]
        deadline = pair(*words_from(first, 0x14))
        source = pair(*words_from(first, 0x24))
        rate = word_float(words_from(first, 0x7C, 1)[0])
        speed = word_float(get(MIX_CLOCK + 0x10)[0]) / SOURCE_BPMS[selected]
        cache_speed = rate if locked else 1
        assert abs(rate - speed) < 1e-6
        assert abs(source - source_tick * 60 * 44_100 / (beat * SOURCE_BPMS[selected] * cache_speed)) <= 2
        first_sample = self.render_replacement(engine, replacements, selected, deadline, source, block)
        return dict(deck=selected, prior_master_bpm=tempo, key_lock=locked, loop_length=loop_length,
                    loop_on_tick=self.loop_on_tick, loop_out_offset=offset, loop_out_tick=tick,
                    cut_tick=cut_tick, projected_source_tick=self.projected_tick,
                    source_tick=source_tick, source_frame=source,
                    deadline_after_input=deadline - frame, first_replacement_sample=first_sample - frame)

    def render_replacement(self, engine, slots, selected, deadline, source, block):
        start = deadline - 255
        matching = [renderer for renderer, launch, cursor in self.live_replacements(slots, selected)
                    if launch == start and abs(cursor - source) <= 256]
        renderer, = matching
        for chunk in range((source - 512) // CHUNK_FRAMES, (source + 1024) // CHUNK_FRAMES + 1):
            self.cache_block(0, chunk, 1, TAG)
        self.prepare_render_context(engine, block)
        origin = start - block
        pcm = [sample for frame in range(origin, deadline + block, block)
               for sample in self.render((renderer,), frame, block)]
        first = next(index for index, (_, right) in enumerate(pcm) if right)
        assert first == block + 1
        assert all(right > 0 for _, right in pcm[first:])
        return origin + first


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = OrdinaryLoopOut(archive)
        replay.tablet = "--tablet" in sys.argv[2:]
        for args in product((0, 1), (96, 150), (False, True), LOOP_LENGTHS,
                            (4096, 8192, 16384, 24576, 32768, 49152)):
            print(json.dumps(replay.replay(*args)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
