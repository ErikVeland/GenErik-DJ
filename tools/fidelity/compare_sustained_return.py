"""Compare sustained PCM from a shared post-scratch source position."""

from array import array
import json
from math import isfinite
from subprocess import run
from sys import argv

from arm_playing_hotcue_render import beat, get, output_clock, output_position, pair, replay, sample_rate

BLOCK = 128
RELEASE_BEAT = 8
RELEASE_FRAME = RELEASE_BEAT * sample_rate // 2
TAG_SCALE = 1 << 24
SETTLED_FRAME = 4 * BLOCK


def compare(probe, seconds):
    frames = round(seconds * sample_rate) // BLOCK * BLOCK
    if frames <= SETTLED_FRAME or seconds > 60:
        raise ValueError("Supply a capture longer than the settling window and at most 60 seconds.")

    original = array("f")
    replay(False, 0, False, False, audio=original, preview_launch=(0, 0, RELEASE_BEAT * beat),
           capture_frames=frames, source_frames=RELEASE_FRAME + frames + 1024,
           pcm_sample=lambda position: 0.125 + position / TAG_SCALE)
    archive_position = pair(*get(output_position, 2))
    archive_clock = pair(*get(output_clock, 2))
    process = run([probe, "sustained-return", str(frames)], capture_output=True)
    if process.returncode:
        raise RuntimeError(process.stderr.decode())
    host = array("f")
    host.frombytes(process.stdout)
    assert len(original) == frames and len(host) == 2 * frames

    def measure(track):
        dry = track[SETTLED_FRAME:]
        assert all(isfinite(sample) for sample in track)
        return {
            "settled_silent_frames": sum(abs(sample) < 0.001 for sample in dry),
            "settled_max_adjacent_step": max(abs(b - a) for a, b in zip(dry, dry[1:])),
            "max_uncompensated_tag_error_frames": max(
                abs(round((sample - 0.125) * TAG_SCALE) - (RELEASE_FRAME + frame))
                for frame, sample in enumerate(dry, SETTLED_FRAME)
            ),
            "release_max_adjacent_step": max(
                abs(track[frame] - track[frame - 1]) for frame in range(1, SETTLED_FRAME)
            ),
        }

    return {
        "scope": "TDJ1 unity-rate voice from supplied release frame; GenErik native two-deck reverse scratch and return",
        "sample_rate": sample_rate, "block_frames": BLOCK, "frames": frames,
        "settled_start": SETTLED_FRAME,
        "tdj1_reported_source_endpoint": archive_position,
        "tdj1_reported_output_endpoint": archive_clock,
        "common_nominal_source_endpoint": RELEASE_FRAME + frames,
        "tdj1": measure(original),
        "host_left": measure(host[::2]),
        "host_right": measure(host[1::2]),
    }


if __name__ == "__main__":
    result = compare(argv[2], float(argv[3]) if len(argv) > 3 else 45)
    print(json.dumps(result, indent=2))
    continuous = all(result[channel]["settled_silent_frames"] == 0 and
                     result[channel]["settled_max_adjacent_step"] <= 2 / TAG_SCALE
                     for channel in ("tdj1", "host_left", "host_right"))
    raise SystemExit(0 if continuous else 3)
