"""Measure TDJ1's retiring audio after an unpromoted saved-loop pad lift."""

import json
from itertools import product
from struct import pack

from arm_hotcue_launch import arm, beat, deck, get, message, pair, put
from arm_key_lock_cache import CHUNK_FRAMES
from arm_playing_hotcue_keylock import TIMING
from arm_saved_loop_keylock import LIFT, LOOP_IN, LOOP_OUT, ORIGIN, PREVIEW, SavedLoopKeyLock, TICKS_PER_BEAT
from arm_scratch_release_cache import CLOCK, CONTROLLER, words
from compare_key_lock import ArchiveStretch, RATE


class SavedPadLift(SavedLoopKeyLock):
    def cache_block(self, index, chunk, speed, tag):
        super().cache_block(index, chunk, speed, tag)
        cache = self.caches[index]
        record = cache + 0x25000 + (get(cache + 0x30B94)[0] - 1) * 0x30
        data, count = get(record + 8)[0], get(record + 0x1C)[0]
        first = chunk * CHUNK_FRAMES
        arm.mem_write(data, pack(f"<{count}i", *(frame * 104 for frame in range(first, first + count))))

    def lift(self):
        self.archive.call(LIFT, CONTROLLER, message, TIMING)

    def render_tail(self, lift, block):
        return [sample for frame in range(lift, lift + 384, block) for sample in self.render(frame, block, True)]

    def take(self, block, flux, launch_delay, released, *, speed=1, locked=False, near_out=False):
        launch = ORIGIN + launch_delay
        self.prepare(speed, locked, bool(launch_delay), flux, block, launch)
        put(CONTROLLER + 8, 9)
        self.archive.call(PREVIEW, deck, CLOCK, 20 * beat, 0, stack_args=(0, 0, 0, 0, 0))
        entry, = self.installs
        cache_rate = speed if locked else 1
        assert entry[0] == launch
        assert all(abs(actual - source / cache_rate) <= 1
                   for actual, source in zip(entry[1:], (LOOP_IN, LOOP_IN, LOOP_OUT))), self.installs
        if near_out:
            # With no scheduled lead, the first callback renders the 255-frame pre-roll.
            loop_out_frame = launch_delay + int((LOOP_OUT - LOOP_IN) / speed) + (0 if launch_delay else 255)
            lift = ORIGIN + ((loop_out_frame - 1) // block) * block
        else:
            settled_frames = 4096 if locked else 512
            lift = ORIGIN + ((launch_delay + settled_frames + block - 1) // block) * block
        for frame in range(ORIGIN, lift, block):
            preview = self.render(frame, block, False)
        assert any(preview)
        put(CLOCK + 0x24, *words(lift))
        phase = 20 * beat + round((lift - launch) * beat * self.clock_bpm / (60 * RATE))
        put(TIMING, CLOCK, phase, 0)
        put(message, 0xA6)
        if released:
            self.lift()
            assert get(CONTROLLER + 0xD8) == (0xFFFFFFFF,)
            assert arm.mem_read(deck + 0xC1, 2) == b"\0\0"
            assert get(deck + 0x1C, 4) == (2 * beat, 0, 3 * beat, 0)
            assert pair(*get(deck + 0x44, 2)) == 4 * TICKS_PER_BEAT
        return self.render_tail(lift, block)


def main():
    archive = ArchiveStretch(b"")
    try:
        probe = SavedPadLift(archive)
        profiles = ((1, False, False), (1, False, True), (0.8, True, False), (1.25, True, False))
        for block, flux, delay, (speed, locked, near_out) in product((64, 96, 128), (False, True), (0, 512), profiles):
            settings = dict(speed=speed, locked=locked, near_out=near_out)
            control = probe.take(block, flux, delay, False, **settings)
            released = probe.take(block, flux, delay, True, **settings)
            expected = [sample * max(0, 255 - i) // 256 for i, sample in enumerate(control)]
            error = max(abs(a - b) for a, b in zip(expected, released))
            assert error == 0 and sum(x != 0 for x in released) == 255, (block, flux, delay, error)
            # The source ramp drops at wrap. Verify the fade spans the seam.
            if near_out:
                assert any(control[i] < control[i - 1] - 10000 for i in range(1, 255))
            print(json.dumps(dict(block=block, flux=flux, delay=delay, nonzero=sum(x != 0 for x in released),
                                  **settings, linear_error=error, control=control, released=released)))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
