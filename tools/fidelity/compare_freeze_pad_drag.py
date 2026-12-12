"""Compare the TDJ1 and GenErik Freeze drag on the same stereo PCM."""

import argparse
from hashlib import sha256
from itertools import product
import json
from math import log10, sqrt
from pathlib import Path
from struct import iter_unpack, pack
from subprocess import check_output, run
from sys import executable
from tempfile import TemporaryDirectory
import wave

from arm_hotcue_launch import arm, get
from arm_key_lock_cache import CHUNK_FRAMES
from arm_scrolling_freeze_pad_mix import MovedLiftMixer, OUTPUT_FRAME, PREROLL
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float

PCM_SCALE = 1 << 24
PRE_DRAG = 256
SOURCE_FRAMES = 300_000


class MusicMixer(MovedLiftMixer):
    base_tick = 0

    def seed(self, frame, _left, _right, following_frames=4096):
        first = (frame - PREROLL) // CHUNK_FRAMES
        last = (frame + following_frames) // CHUNK_FRAMES
        for chunk in range(first, last + 1):
            self.cache_block(0, chunk, 1, 0)
            cache = self.caches[0]
            slot = get(cache + 0x30B94)[0] - 1
            start = chunk * CHUNK_FRAMES
            stereo = self.samples[start:start + CHUNK_FRAMES]
            assert len(stereo) == CHUNK_FRAMES
            for pointer, samples in zip(get(cache + 0x25000 + slot * 0x30 + 8, 2), zip(*stereo)):
                arm.mem_write(pointer, pack(f"<{CHUNK_FRAMES}i", *(sample * 512 for sample in samples)))


def host_capture(binary, source, block, duration, streamed, speed):
    process = run([binary, "freeze-pad-drag", source, str(block), str(duration), str(int(streamed)), str(speed)],
                  capture_output=True, check=True)
    fields = ("pad", "scratch", "outgoing_at_lift", "continuation", "deadline", "settled_cursor")
    track = dict(zip(fields, map(float, process.stderr.split()), strict=True))
    return track, list(iter_unpack("<2f", process.stdout))


def inner(left, right):
    return sum(a * b for pair_a, pair_b in zip(left, right, strict=True) for a, b in zip(pair_a, pair_b))


def differences(reference, candidate):
    reference_power = inner(reference, reference)
    candidate_power = inner(candidate, candidate)
    assert min(reference_power, candidate_power) > 0
    error_power = sum((a - b) ** 2 for pair_a, pair_b in zip(reference, candidate, strict=True)
                      for a, b in zip(pair_a, pair_b))
    return dict(level_db=10 * log10(candidate_power / reference_power),
                relative_rms=sqrt(error_power / reference_power),
                correlation=inner(reference, candidate) / sqrt(reference_power * candidate_power))


def compare(binary, source, mixer, template, block, duration, speed):
    archive, pad, drag = mixer.capture_drag(template, block, duration, False)
    host, candidate = host_capture(binary, source, block, duration, False, speed)
    assert (host, candidate) == host_capture(binary, source, block, duration, True, speed)
    assert host["scratch"] == archive["anchor_frame"] - PREROLL
    assert abs(host["outgoing_at_lift"] - archive["outgoing_at_lift"]) < 1
    assert abs(host["settled_cursor"] - archive["settled_cursor"]) <= 1.001
    assert host["continuation"] == archive["continuation"]
    assert host["deadline"] == archive["deadline"] - OUTPUT_FRAME
    reference = [(l / PCM_SCALE, r / PCM_SCALE) for l, r in pad + drag]
    assert len(reference) == len(candidate) == PRE_DRAG + duration + 1024
    before = reference[:PRE_DRAG]
    other = candidate[:PRE_DRAG]
    # The host records the master bus. The archive records the deck bus.
    gain = inner(before, other) / inner(other, other)
    assert abs(gain - 1) < 0.001
    candidate = [(gain * l, gain * r) for l, r in candidate]
    deadline = PRE_DRAG + archive["deadline"] - OUTPUT_FRAME - 512
    spans = dict(pad=(0, PRE_DRAG), drag_entry=(PRE_DRAG, PRE_DRAG + 256),
                 scratch=(PRE_DRAG + 256, PRE_DRAG + duration),
                 lift_fade=(deadline - PREROLL, deadline), continuation=(deadline + 64, len(reference) - 8))
    windows = {name: differences(reference[start:end], candidate[start:end])
               for name, (start, end) in spans.items()}
    start, end = spans["continuation"]
    settled_lag = min(range(-8, 9),
                      key=lambda lag: differences(reference[start:end], candidate[start + lag:end + lag])["relative_rms"])
    assert settled_lag == 0
    assert all(row["relative_rms"] < 0.006 for row in windows.values()), windows
    return dict(block=block, duration=duration, host_gain=gain, speed=speed,
                archive_scratch=archive["anchor_frame"] - PREROLL,
                archive_lift_frame=archive["outgoing_at_lift"], archive_continuation=archive["continuation"],
                archive_settled_cursor=archive["settled_cursor"],
                archive_deadline=archive["deadline"] - OUTPUT_FRAME, host=host,
                windows=windows, settled_lag=settled_lag,
                settled_aligned=differences(reference[start:end], candidate[start + settled_lag:end + settled_lag]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive")
    parser.add_argument("binary")
    parser.add_argument("excerpts", nargs="+")
    parser.add_argument("--varispeed", action="store_true")
    args = parser.parse_args()
    capture = Path(__file__).with_name("arm_scrolling_freeze_pad_mix.py")
    template = json.loads(check_output([executable, capture, args.archive, "--capture"], text=True))[0]
    archive = ArchiveStretch(b"")
    try:
        mixer = MusicMixer(archive)
        with TemporaryDirectory(prefix="generik-freeze-drag-") as directory:
            source = Path(directory) / "stereo.s16le"
            for excerpt in map(Path, args.excerpts):
                with wave.open(str(excerpt), "rb") as reader:
                    assert (reader.getnchannels(), reader.getsampwidth(), reader.getframerate()) == (2, 2, RATE)
                    pcm = reader.readframes(SOURCE_FRAMES)
                assert len(pcm) == 4 * SOURCE_FRAMES
                mixer.samples = list(iter_unpack("<hh", pcm))
                source.write_bytes(pcm)
                speeds = (0.8, 1.25) if args.varispeed else (1,)
                for speed, block, duration in product(speeds, (64, 128, 256), (512, 3584)):
                    mixer.playback_rate = word_float(float_word(speed))
                    row = compare(args.binary, source, mixer, template, block, duration, speed)
                    print(json.dumps(dict(excerpt=excerpt.name, pcm_sha256=sha256(pcm).hexdigest(), **row)))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
