"""Replay fixed-grid saved-loop tempo edits through the original TDJ1 mixer."""

from itertools import product
import json
from math import ceil
from struct import unpack

from arm_hotcue_controller_clock import MIX_DECKS
from arm_hotcue_launch import arm, beat, deck, get, message, pair, put, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_playing_hotcue_keylock import RATE_UPDATE, TIMING
from arm_saved_loop_keylock import LIFT, ORIGIN, PLAY, PREVIEW, SavedLoopKeyLock
from arm_scratch_release_cache import CLOCK, CONTROLLER, TAG, words
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_D9, UC_ARM_REG_R0, UC_ARM_REG_R1


REPLACEMENT_LEAD = 512
FADER_PROJECTION = 0x17C426


class TempoEdit(SavedLoopKeyLock):
    def __init__(self, archive):
        super().__init__(archive)
        arm.hook_add(UC_HOOK_CODE, self.record_projection, begin=FADER_PROJECTION, end=FADER_PROJECTION)

    def record_projection(self, cpu, _address, _size, _unused):
        source = pair(cpu.reg_read(UC_ARM_REG_R0), cpu.reg_read(UC_ARM_REG_R1))
        rate = word_float(cpu.reg_read(UC_ARM_REG_D9) & 0xFFFFFFFF)
        self.projection = (source, rate)

    def prepare_dispatcher(self, speed, block, sync, target, ready):
        launch = ORIGIN + REPLACEMENT_LEAD * sync
        super().prepare(speed, True, sync, True, block, launch)
        # Allow the dispatcher to mix the preview, saved-loop exit and tempo replacement together.
        allocate = self.archive.allocate
        original_engine = get(voice + 0x1C8)[0]
        self.engine = allocate(0x9800)
        arm.mem_write(self.engine, bytes(arm.mem_read(original_engine, 0x6D00)))
        put(voice + 0x1C8, self.engine)
        self.position_report, self.clock_report = self.engine + 0x1C20, self.engine + 0x3C20
        extra = tuple(allocate(0x500) for _ in range(6))
        for slot in extra:
            self.archive.call(0x194030, slot, 2)
            put(slot + 0x134, 1 << 24)
            put(slot + 0x160, 1 << 24)
        self.voices += extra
        empty = allocate(0x500)
        put(self.engine + 0x20, *extra, *[empty] * (256 - len(self.voices)))
        left, right, *work = self.buffers
        put(self.engine + 4, *work)
        self.outputs, channel = allocate(8), allocate(0xB0)
        put(self.outputs, channel)
        put(channel + 4, left, right)
        put(channel + 0x94, float_word(1), 1, float_word(1), float_word(1))
        if ready and target != 1:
            for chunk in range(int(39000 / target) // CHUNK_FRAMES, ceil(100000 / target / CHUNK_FRAMES)):
                self.cache_block(1, chunk, target, TAG * 3)
        if not ready and target == 1:
            cache = self.caches[0]
            arm.mem_write(cache + 0x25000, bytes(0x30 * get(cache + 0x30B94)[0]))
            put(cache + 0x30B94, 0)

    def change_rate(self, frame, target, sync):
        put(CLOCK + 0x24, *words(frame))
        if sync:
            rebased = self.archive.allocate(20)
            self.archive.call(0x173838, rebased, CLOCK, float_word(target * 120), *words(frame))
            put(CLOCK, *get(rebased, 5))
        put(deck + 0x190, float_word(target))
        put(RATE_UPDATE, float_word(target))
        self.archive.call(0x17FE18, deck, RATE_UPDATE, CLOCK)
        assert get(voice + 0x124)[0] == float_word(target)

    def lift(self, frame):
        assert pair(*get(self.clock_report, 2)) == frame
        clock_frame = pair(*get(CLOCK, 2))
        clock_beat = pair(*get(CLOCK + 8, 2))
        bpm = word_float(get(CLOCK + 16)[0])
        phase = clock_beat + round((frame - clock_frame) * beat * bpm / (60 * RATE))
        put(CLOCK + 0x24, *words(frame))
        put(TIMING, CLOCK, *words(phase))
        put(message, 0xA6)
        self.archive.call(PLAY, CONTROLLER, CLOCK, TIMING + 4)
        self.archive.call(LIFT, CONTROLLER, message, TIMING)
        assert get(CONTROLLER + 0xD8) == (0xFFFFFFFF,)
        return self.installs[-1][0] - ORIGIN

    def render_block(self, frame, block):
        left, right, *_ = self.buffers
        for lane in self.buffers:
            arm.mem_write(lane, bytes(block * 4))
        self.archive.call(MIX_DECKS, self.engine, *words(frame), left,
                          stack_args=(right, self.outputs, 1, block, 0))
        pcm = unpack(f"<{block}i", arm.mem_read(left, 4 * block))
        return dict(frame=frame - ORIGIN, report=pair(*get(self.position_report, 2)),
                    cache_cursor=[pair(*get(slot + 12, 2)) for slot in self.voices],
                    pcm=[min(pcm), max(pcm)], active=[arm.mem_read(slot + 4, 1)[0] for slot in self.voices])

    def measure_edit(self, speed, target, sync, edit, block, ready=True):
        self.prepare_dispatcher(speed, block, sync, target, ready)
        self.projection = None
        self.archive.call(PREVIEW, deck, CLOCK, 20 * beat, 0, stack_args=(0, 0, 0, 0, 0))
        edit_frame, deadline, restart, edit_report = None, None, None, None
        lift = 3200
        if edit == "held":
            edit_frame = 1536
        elif edit == "queued":
            edit_frame = lift + block
        rows = []
        for elapsed in range(0, 32768, block):
            frame = ORIGIN + elapsed
            if elapsed == edit_frame:
                edit_report = pair(*get(self.position_report, 2))
                prior_installs = len(self.installs)
                self.change_rate(frame, target, sync)
                assert len(self.installs) == prior_installs + 1
                restart = self.installs[-1]
                assert restart[0] - frame == REPLACEMENT_LEAD
                source, rate = self.projection
                projected_source = int(source + rate * REPLACEMENT_LEAD)
                assert restart[1] == int(projected_source / word_float(float_word(target)))
            if elapsed == lift:
                deadline = self.lift(frame)
                if edit == "fade":
                    edit_frame = (deadline // block + 1) * block
                elif edit == "released":
                    edit_frame = ceil((deadline + 1024) / block) * block
            rows.append(self.render_block(frame, block))
            if deadline is not None and elapsed >= deadline + 4096:
                break
        assert (restart is None) == (edit == "control")
        if edit == "queued":
            initial = next(row for row in rows if row["frame"] == lift)
            replacement = next(row for row in rows if row["frame"] == restart[0] - ORIGIN)
            assert initial["active"][1] and not replacement["active"][1]
            release_advanced = replacement["cache_cursor"][1] > initial["cache_cursor"][1]
            assert release_advanced == (not sync)
            if ready:
                assert replacement["pcm"][0] > 0
            else:
                assert replacement["pcm"] == [0, 0]
        return dict(rate=speed, target=target, sync=sync, edit=edit, edit_frame=edit_frame, block=block,
                    lift=lift, alternate_ready=ready, deadline=deadline, edit_report=edit_report,
                    destination=round(self.resume_beats[0] * RATE / (2 * beat)), restart=restart,
                    installs=self.installs.copy(), projection=self.projection, requests=self.source_requests(), rows=rows)


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = TempoEdit(archive)
        changes = ((0.8, 1.25), (1.25, 0.8), (1, 1.25), (1.25, 1))
        edits = ("control", "held", "queued", "fade", "released")
        for (speed, target), sync, edit, block in product(changes, (False, True), edits, (64, 128)):
            print(json.dumps(replay.measure_edit(speed, target, sync, edit, block)), flush=True)
        for (speed, target), sync in product(changes, (False, True)):
            print(json.dumps(replay.measure_edit(speed, target, sync, "queued", 128, ready=False)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
