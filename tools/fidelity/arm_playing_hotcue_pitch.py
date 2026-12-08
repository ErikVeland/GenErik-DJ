"""Measure tonal playback after a playing Hotcue through the TDJ1 mixer."""

import json
from math import sin, tau
from struct import pack

from arm_hotcue_launch import arm, get, put
from arm_key_lock_cache import CHUNK_FRAMES
from arm_playing_hotcue_keylock import HotcueMix
from arm_scratch_release_cache import BLOCK, TAG
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float


TONE_HZ = 440
CLOCK_SWITCH = 8
CLOCK_SCALE = word_float(0x3FCE3175)
WINDOWS = ((3, CLOCK_SWITCH), (12, 28), (96, 152))


def pitch(samples):
    crossings = [
        index + (TAG - first) / (second - first)
        for index, (first, second) in enumerate(zip(samples, samples[1:]))
        if first < TAG <= second
    ]
    assert len(crossings) > 2, crossings
    return RATE * (len(crossings) - 1) / (crossings[-1] - crossings[0])


class TonalHotcue(HotcueMix):
    capture_blocks = 160
    max_cache_rate = 2
    warm_floor = 0

    def __init__(self, archive):
        super().__init__(archive)
        self.clock_rate = 1
        self.follow_clock = True

    def cache_block(self, index, chunk, speed, tag):
        cache = self.caches[index]
        slot = get(cache + 0x30B94)[0]
        super().cache_block(index, chunk, speed, tag)
        record = cache + 0x25000 + slot * 0x30
        data = get(record + 8)[0]
        length = get(record + 0x1C)[0]
        first = chunk * CHUNK_FRAMES
        tone = [
            tag + round(tag * 0.5 * sin(tau * TONE_HZ * frame / RATE))
            for frame in range(first, first + length)
        ]
        arm.mem_write(data, pack(f"<{length}i", *tone))

    def update_mixer_clock(self, context, callback):
        rate = self.clock_rate if callback is not None and callback >= CLOCK_SWITCH else 1
        reference_rate = rate if self.follow_clock else 1
        put(context + 0x44, float_word(rate), 1, float_word(reference_rate * CLOCK_SCALE), float_word(CLOCK_SCALE))

    def measure_replacement(self, blocks, samples, raw_start):
        assert min(samples) > 0
        assert blocks[CLOCK_SWITCH - 1]["replacement_cursor"] == raw_start + CLOCK_SWITCH * BLOCK
        windows = []
        for start, end in WINDOWS:
            advance = blocks[end - 1]["replacement_cursor"] - blocks[start - 1]["replacement_cursor"]
            windows.append({
                "start_callback": start,
                "end_callback": end,
                "pitch_hz": pitch(samples[start * BLOCK:end * BLOCK]),
                "source_frames_per_output_frame": advance / ((end - start) * BLOCK),
            })
        before, during, settled = windows
        settled_rate = self.clock_rate if self.follow_clock else 1
        assert abs(before["pitch_hz"] - TONE_HZ) < 0.05, before
        low_rate, high_rate = sorted((1, self.clock_rate))
        assert low_rate - 0.001 < during["pitch_hz"] / TONE_HZ < high_rate + 0.001, during
        assert abs(settled["pitch_hz"] - TONE_HZ * settled_rate) < 0.05, settled
        assert abs(settled["source_frames_per_output_frame"] - settled_rate) < 0.001, settled
        return {"clock_rate": self.clock_rate, "follow_clock": self.follow_clock, "pitch_windows": windows}


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = TonalHotcue(archive)
        cases = []
        for rate, follow in ((1, True), (0.8, True), (1.25, True), (1.5, True),
                             (0.8, False), (1.25, False), (1.5, False)):
            replay.clock_rate, replay.follow_clock = rate, follow
            cases.append(replay.mix_case(1.25, 1, 0, 5, sync=True))
        print(json.dumps({"sample_rate": RATE, "tone_hz": TONE_HZ, "callback_frames": BLOCK,
                          "clock_switch_callback": CLOCK_SWITCH, "cases": cases}, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
