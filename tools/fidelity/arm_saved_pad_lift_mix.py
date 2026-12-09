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

    def take(self, block, flux, launch_delay, released):
        launch = ORIGIN + launch_delay
        self.prepare(1, False, bool(launch_delay), flux, block, launch)
        put(CONTROLLER + 8, 9)
        self.archive.call(PREVIEW, deck, CLOCK, 20 * beat, 0, stack_args=(0, 0, 0, 0, 0))
        assert self.installs == [(launch, LOOP_IN, LOOP_IN, LOOP_OUT)], self.installs
        lift = ORIGIN + ((launch_delay + 512 + block - 1) // block) * block
        for frame in range(ORIGIN, lift, block):
            preview = self.render(frame, block, False)
        assert preview[0] and preview[-1] > preview[0]
        put(CLOCK + 0x24, *words(lift))
        phase = 20 * beat + round((lift - launch) * beat / (RATE / 2))
        put(TIMING, CLOCK, phase, 0)
        put(message, 0xA6)
        if released:
            self.archive.call(LIFT, CONTROLLER, message, TIMING)
            assert get(CONTROLLER + 0xD8) == (0xFFFFFFFF,)
            assert arm.mem_read(deck + 0xC1, 2) == b"\0\0"
            assert get(deck + 0x1C, 4) == (2 * beat, 0, 3 * beat, 0)
            assert pair(*get(deck + 0x44, 2)) == 4 * TICKS_PER_BEAT
        return [sample for frame in range(lift, lift + 384, block) for sample in self.render(frame, block, True)]


def main():
    archive = ArchiveStretch(b"")
    try:
        probe = SavedPadLift(archive)
        for block, flux, delay in product((64, 96, 128), (False, True), (0, 512)):
            control = probe.take(block, flux, delay, False)
            released = probe.take(block, flux, delay, True)
            expected = [sample * max(0, 255 - i) // 256 for i, sample in enumerate(control)]
            error = max(abs(a - b) for a, b in zip(expected, released))
            assert error == 0 and sum(x != 0 for x in released) == 255, (block, flux, delay, error)
            print(json.dumps(dict(block=block, flux=flux, delay=delay, nonzero=sum(x != 0 for x in released),
                                  linear_error=error, control=control, released=released)))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
