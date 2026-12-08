"""Compare the compiled GenErik magnetic fitter with the archived TDJ1 writer."""

from argparse import ArgumentParser
import json
import math
from pathlib import Path
from random import Random
import statistics
from struct import pack
import subprocess

from arm_magnetic_grid_fit import MagneticFit


SAVED_GRID = {"bpm": 124, "anchorTicks": 2048}


def fixture(name, guide, onsets, weights=None, saved=SAVED_GRID):
    weights = [1.0] * len(onsets) if weights is None else weights
    return {
        "name": name,
        "guide": guide,
        "events": [{"seconds": time, "weight": weight} for time, weight in zip(onsets, weights, strict=True)],
        "saved": saved,
    }


def cases(stereo_evidence):
    standard = [4 + 0.5 * index for index in range(4)]
    shifted = [mark + 0.04 for mark in standard]
    spaced = [4.04 + 0.25 * index for index in range(8)]
    output = [
        fixture("irregular", standard, [4.04, 4.41, 5.05, 5.4]),
        fixture("short_cache", [0.75, 1.25, 1.75, 2.25], [0.8, 1.28]),
        fixture("sparse_near_bar_edge", [3.98, 4.48, 4.98, 5.48], []),
        fixture("half_beat_boundary", standard, [time + 0.25 for time in standard]),
        fixture("no_saved_grid", standard, [], saved=None),
        fixture("low_bpm_uses_saved_grid", [4 + 60 / 35 * index for index in range(4)], []),
        fixture("high_bpm_uses_saved_grid", [4 + 60 / 260 * index for index in range(4)], [],
                saved={"bpm": 125, "anchorTicks": -3672}),
        fixture("weighted_offbeats", standard, spaced, [1, 6] * 4),
        fixture("weighted_offbeat_guide", [mark + 0.28 for mark in standard], spaced, [1, 6] * 4),
        fixture("zero_weights", standard, [mark + 0.28 for mark in standard], [0] * 4),
        fixture("before_file_start", [-0.08, 0.42, 0.92, 1.42], [0.015, 0.49, 1.01, 1.52, 2.01]),
        fixture("eight_guide_marks", [4 + 0.49 * index for index in range(8)], spaced, [2, 1] * 4),
        fixture("next_to_exact_beats", standard,
                [near for mark in standard for near in (math.nextafter(mark, 0), mark, math.nextafter(mark, math.inf))]),
        fixture("signed_times_around_zero", [-1.9, -1.4, -0.9, -0.4],
                [-0.51, -0.5, -0.49999, -0.001, 0, 0.0001, 0.51]),
        fixture("very_large_event_times", standard,
                [134217727.31, 134217728.01, 134217728.25, 134217729.7, 134217730.15]),
    ]
    for tempo in (108.75, 109.25, 120, 133.1, 133.6):
        output.append(fixture(f"tempo_gate_{tempo}", shifted, [4.04 + index * 60 / tempo for index in range(4)]))

    rng = Random(763)
    for index in range(96):
        period = rng.uniform(0.3, 0.9)
        guide = [4 + beat * period for beat in range(4)]
        onsets = sorted(3 + 6 * rng.random() for _ in range(rng.randint(3, 32)))
        output.append(fixture(f"weighted_{index}", guide, onsets, [rng.uniform(0, 2) for _ in onsets]))

    if stereo_evidence:
        stereo = json.loads(stereo_evidence.read_text())
        for label in ("synthetic", "music_excerpts"):
            for index, measurement in enumerate(stereo[label]):
                records = measurement["records"]
                output.append(fixture(f"stereo_{label}_{index}", [0.75, 1.25, 1.75, 2.25],
                                      [event[0] for event in records], [event[1] for event in records]))

    for count in (128, 512, 2048):
        for index in range(3):
            onsets = [0.04 + beat * 0.5 + rng.uniform(-0.023, 0.023) for beat in range(count)]
            output.append(fixture(f"track_{count}_{index}", standard, onsets, [rng.uniform(0, 1) for _ in onsets]))
    return output


def archive_result(probe, case):
    records = b"".join(pack("<dff", event["seconds"], event["weight"], 0) for event in case["events"])
    saved = case["saved"]
    result = probe.fit_records(records, case["guide"], analysis_bpm=saved["bpm"] if saved else 0,
                               saved_bpm=saved["bpm"] if saved else 0, saved_anchor=saved["anchorTicks"] if saved else 0)
    commit = result["commit"]
    return None if commit is None else {"bpm": commit["bpm"], "anchorTicks": commit["anchor_ticks"]}


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("native_probe", type=Path)
    parser.add_argument("--stereo-evidence", type=Path)
    parser.add_argument("--quick", action="store_true")
    args = parser.parse_args()
    fixtures = cases(args.stereo_evidence)
    if args.quick:
        fixtures = fixtures[:20]
    results = json.loads(subprocess.run([args.native_probe.resolve()], input=json.dumps(fixtures), text=True,
                                        stdout=subprocess.PIPE, check=True).stdout)
    probe = MagneticFit()
    measurements = []
    try:
        for case, native in zip(fixtures, results, strict=True):
            assert case["name"] == native["name"]
            expected = archive_result(probe, case)
            result = native.get("result")
            if result is not None:
                result = {"bpm": pack("<f", result["bpm"]).hex(), "anchorTicks": result["anchorTicks"]}
            if expected is not None:
                expected = {"bpm": pack("<f", expected["bpm"]).hex(), "anchorTicks": expected["anchorTicks"]}
            measurements.append({"archive": expected, "native": result, **case,
                                 "elapsedNanoseconds": native["elapsedNanoseconds"], "matched": result == expected})
    finally:
        probe.accelerate.close()
    medians = {}
    for count in (128, 512, 2048):
        durations = [result["elapsedNanoseconds"] for result in measurements
                     if result["name"].startswith(f"track_{count}_")]
        if durations:
            medians[count] = statistics.median(durations)
    print(json.dumps({"cases": measurements, "median_native_nanoseconds": medians}, indent=2))
    return int(any(not result["matched"] for result in measurements))


if __name__ == "__main__":
    raise SystemExit(main())
