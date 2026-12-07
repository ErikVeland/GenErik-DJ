"""Measure the saved TDJ1 session with a header template and a 20 ms audio envelope."""

import argparse
from array import array
import json
import math
from pathlib import Path
import subprocess
import sys

SAMPLE_RATE = 48_000
AUDIO_STEP = 0.02
VIDEO_RATE = 5
HEADER_CROP = "crop=308:38:862:670,scale=154:19,format=gray"
HEADER_SIZE = 154 * 19


def decode(source, *options):
    return subprocess.check_output(
        ["ffmpeg", "-nostdin", "-v", "error", "-i", str(source), *options, "pipe:1"]
    )


def consecutive_ranges(mask, step, minimum):
    ranges = []
    start = None
    for i, selected in enumerate([*mask, False]):
        if selected and start is None:
            start = i
        elif not selected and start is not None:
            if i - start >= minimum:
                ranges.append([round(start * step, 3), round(i * step, 3)])
            start = None
    return ranges


def header_matches(source):
    pixels = decode(
        source, "-an", "-vf", f"fps={VIDEO_RATE},{HEADER_CROP}",
        "-pix_fmt", "gray", "-f", "rawvideo",
    )
    frames = [pixels[i:i + HEADER_SIZE] for i in range(0, len(pixels), HEADER_SIZE)]
    if not frames or len(frames[-1]) != HEADER_SIZE:
        raise ValueError("The video must contain complete header crops.")
    template = frames[52 * VIDEO_RATE]

    def distance(frame):
        return sum(abs(previous - current) for previous, current in zip(template, frame)) / HEADER_SIZE

    errors = [distance(frame) for frame in frames]
    if min(errors[50 * VIDEO_RATE - 2:50 * VIDEO_RATE + 3]) < 8:
        raise ValueError("The negative control at 50 seconds matches the header.")
    for positive_second in (54, 88, 92):
        if errors[positive_second * VIDEO_RATE] >= 8:
            raise ValueError(f"The visible header at {positive_second} seconds does not match.")
    return consecutive_ranges([error < 8 for error in errors], 1 / VIDEO_RATE, 2), errors


def audio_levels(source):
    pcm = array("f")
    pcm.frombytes(
        decode(source, "-vn", "-ar", str(SAMPLE_RATE), "-ac", "2", "-f", "f32le")
    )
    if sys.byteorder != "little":
        pcm.byteswap()
    window_samples = 2 * round(SAMPLE_RATE * AUDIO_STEP)
    windows = [pcm[i:i + window_samples] for i in range(0, len(pcm), window_samples)]
    levels = [
        10 * math.log10(max(sum(sample * sample for sample in window) / len(window), 1e-20))
        for window in windows
    ]
    return levels, round(len(pcm) / 2 / SAMPLE_RATE, 6)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("movie", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    header_ranges, errors = header_matches(args.movie)
    levels, duration = audio_levels(args.movie)
    audible = consecutive_ranges([level > -55 for level in levels], AUDIO_STEP, 10)
    quiet = consecutive_ranges([level < -65 for level in levels], AUDIO_STEP, 5)
    output = {
        "audio_duration_seconds": duration,
        "audio_window_seconds": AUDIO_STEP,
        "first_sustained_audio_above_minus_55_dbfs_seconds": audible[0][0] if audible else None,
        "near_silent_ranges_below_minus_65_dbfs_at_least_100_ms": quiet,
        "recommendation_header_sample_interval_seconds": 1 / VIDEO_RATE,
        "recommendation_header_ranges_seconds": header_ranges,
        "recommendation_template_mean_pixel_error_at_control_seconds": {
            str(t): round(errors[t * VIDEO_RATE], 2) for t in (50, 52, 54, 84, 88, 92, 96, 104)
        },
    }
    args.output.write_text(json.dumps(output, indent=2) + "\n")


if __name__ == "__main__":
    main()
