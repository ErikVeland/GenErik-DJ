"""Render an archived ordinary Stop and an uninterrupted source ramp."""

from itertools import product
import json
from struct import pack

from arm_hotcue_launch import arm, get
from arm_key_lock_cache import CHUNK_FRAMES
from arm_queued_play_sequence import ArchiveStretch, QueuedPlay


class StopRamp(QueuedPlay):
    def cache_block(self, index, chunk, speed, tag):
        super().cache_block(index, chunk, speed, tag)
        cache = self.caches[index]
        record = cache + 0x25000 + (get(cache + 0x30B94)[0] - 1) * 0x30
        data = get(record + 8)[0]
        count = get(record + 0x1C)[0]
        first = chunk * CHUNK_FRAMES
        arm.mem_write(data, pack(f"<{count}i", *(frame * 104 for frame in range(first, first + count))))


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = StopRamp(archive)
        rows = []
        for size, cue in product((32, 64, 96, 127, 128), (4800, 5000)):
            control = replay.run(size, None, cue, stop=False)
            actual = replay.run(size, None, cue, stop=True)
            expected = [sample * max(0, 255 - index) // 256 for index, sample in enumerate(control)]
            assert actual == expected, (size, cue)
            assert sum(sample != 0 for sample in actual) == 255
            rows.append(dict(callback=size, cue=cue, tail_frames=255, control=control, stopped=actual))
        print(json.dumps(rows, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
