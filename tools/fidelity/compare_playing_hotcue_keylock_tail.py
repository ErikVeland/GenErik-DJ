"""Compare the outgoing Key Lock fade against uninterrupted stereo playback."""

import argparse
from itertools import product
import json
from math import isfinite, sqrt
from pathlib import Path
from struct import iter_unpack
from subprocess import check_output


def capture(probe, rate, ratio, warm, block, jump, streamed):
    args = [str(probe), str(rate), str(ratio), str(warm), str(block), str(int(jump)), str(int(streamed))]
    return list(iter_unpack("<ff", check_output(args)))


def compare(probe, rate, ratio, warm, block):
    length = round(256 * rate / 44100)
    normal = capture(probe, rate, ratio, warm, block, False, False)
    jump = capture(probe, rate, ratio, warm, block, True, False)
    assert normal == capture(probe, rate, ratio, warm, block, False, True)
    assert jump == capture(probe, rate, ratio, warm, block, True, True)
    assert len(normal) == len(jump) == round(384 * rate / 44100)
    errors = [
        actual - continued * (length - 1 - frame) / length
        for frame, (mixed, reference) in enumerate(zip(jump[:length - 1], normal))
        for actual, continued in zip(mixed, reference)
    ]
    assert all(isfinite(error) for error in errors)
    assert all(sample == 0 for stereo in jump[length:] for sample in stereo)
    return {"peak_error": max(map(abs, errors)), "rms_error": sqrt(sum(error * error for error in errors) / len(errors))}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("probe", type=Path)
    parser.add_argument("--baseline", type=Path)
    args = parser.parse_args()
    cases = []
    offsets_and_blocks = ((0, 128), (1, 96), (63, 64), (257, 128), (623, 128), (977, 96), (1255, 64))
    for rate, ratio, (offset, block) in product((44100, 48000, 96000), (0.8, 1, 1.25, 1.5), offsets_and_blocks):
        warm = round(8192 * rate / 44100) + offset
        result = {"rate": rate, "ratio": ratio, "warm": warm, "block": block,
                  "after": compare(args.probe.resolve(), rate, ratio, warm, block)}
        assert result["after"]["peak_error"] < 1e-4, result
        if args.baseline:
            result["before"] = compare(args.baseline.resolve(), rate, ratio, warm, block)
            if ratio == 1:
                assert result["before"] == result["after"], result
            else:
                assert result["after"]["rms_error"] < result["before"]["rms_error"] * 0.01, result
        cases.append(result)
    print(json.dumps({"resident_stream_equal": True, "cases": cases}, indent=2))


if __name__ == "__main__":
    main()
