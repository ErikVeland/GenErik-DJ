"""Read saved Beat This windows; report why a timing candidate needs review.

The diagnostic never generates or accepts a grid. Model peaks are not human
beat annotations, and bar spacing is evidence for review, not a meter label.
"""
import argparse
import base64
import collections
import hashlib
import json
import math
import pathlib
import statistics
import struct


def read_windows(folder):
    paths = sorted(folder.glob("window-*.json"), key=lambda f: int(f.stem[7:]))
    if not paths:
        raise ValueError("No prediction windows.")
    header = json.loads(paths[0].read_bytes())
    identity, inference = header["audio"], header["inferenceID"]
    frames = math.floor(identity["frameCount"] * 22050 / identity["sampleRate"] + 0.5) // 441 + 1
    if not 0 < frames <= 24 * 3600 * 50 + 1:
        raise ValueError("Invalid duration.")
    starts = list(range(-6, frames - 6, 1488))
    if frames > 1488:
        starts[-1] = frames - 1500 + 6
    if len(paths) != len(starts):
        raise ValueError("Incomplete prediction windows.")
    beats, bars = [], []
    for index, (path, start) in enumerate(zip(paths, starts)):
        if path.stat().st_size > 32768:
            raise ValueError("Oversized window.")
        saved = json.loads(path.read_bytes())
        w = saved["window"]
        # Swift JSONEncoder.sorted encodes forward slashes as escaped slashes.
        canonical = json.dumps(w, sort_keys=True, separators=(",", ":")).replace("/", "\\/")
        if (saved["audio"] != identity or saved["inferenceID"] != inference
                or path.name != f"window-{index}.json" or w["index"] != index or w["start"] != start
                or hashlib.sha256(canonical.encode()).hexdigest() != saved["digest"]):
            raise ValueError("Window identity or digest mismatch.")
        payload = base64.b64decode(w["logits"], validate=True)
        if len(payload) != 12000:
            raise ValueError("Invalid prediction vector length.")
        values = struct.unpack("<3000f", payload)
        if not all(math.isfinite(v) for v in values):
            raise ValueError("Nonfinite prediction.")
        first, end = max(6, len(beats) - start), min(1494, frames - start)
        if not 0 <= first <= end <= 1500:
            raise ValueError("Invalid window coverage.")
        beats.extend(values[first:end])
        bars.extend(values[1500 + first:1500 + end])
    if len(beats) != frames or len(bars) != frames:
        raise ValueError("Incomplete timeline.")
    return identity, inference, beats, bars


def peaks(logits):
    groups, group = [], []
    previous = -2
    for index, value in enumerate(logits):
        if value <= 0 or max(logits[max(0, index - 3):index + 4]) > value:
            continue
        if index > previous + 1 and group:
            groups.append(group)
            group = []
        group.append(index)
        previous = index
    if group:
        groups.append(group)
    times = []
    for group in groups:
        position = sum(group) / len(group)
        index = round(position)
        if (abs(position - index) < 1e-7 and 0 < index < len(logits) - 1
                and logits[index] > logits[index - 1] and logits[index] > logits[index + 1]):
            left, center, right = logits[index - 1:index + 2]
            curvature = left - 2 * center + right
            if curvature < -1e-9:
                position += max(-0.5, min(0.5, 0.5 * (left - right) / curvature))
        times.append(position / 50 + 0.008)
    return times


def summarize(beats, bars):
    bt, downbeats = peaks(beats), peaks(bars)
    import bisect
    intervals = [right - left for left, right in zip(bt, bt[1:])]
    median = statistics.median(intervals) if intervals else None
    outliers = (sum(not 0.88 * median <= interval <= 1.12 * median for interval in intervals)
                if median else 0)
    matched, unmatched = [], 0
    for time in downbeats:
        index = bisect.bisect_left(bt, time)
        candidates = [i for i in (index - 1, index) if 0 <= i < len(bt)]
        if not candidates:
            unmatched += 1
            continue
        nearest = min(candidates, key=lambda i: abs(bt[i] - time))
        if abs(bt[nearest] - time) > 0.06:
            unmatched += 1
        elif not matched or nearest != matched[-1]:
            matched.append(nearest)
    spacing = collections.Counter(right - left for left, right in zip(matched, matched[1:]))
    phase = collections.Counter(i % 4 for i in matched)
    four_support = min(spacing[4] / sum(spacing.values()), max(phase.values()) / sum(phase.values())) if spacing else None
    return dict(beatPeaks=len(bt), barPeaks=len(downbeats), intervals=len(intervals),
                medianIntervalSeconds=median, intervalsOutsideTwelvePercent=outliers,
                unmatchedBarPeaks=unmatched, barBeatSpacings=dict(sorted(spacing.items())),
                fourBeatSupport=four_support, requiresReview=(len(bt) < 16 or len(matched) < 4
                or outliers > 0 or unmatched > 0 or four_support is None or four_support < 0.9))


def audit(root):
    rows = []
    for folder in sorted(root.glob("DeepAnalysis/*/*")):
        if not folder.is_dir():
            continue
        try:
            identity, inference, beats, bars = read_windows(folder)
            rows.append(dict(identity=identity, inferenceID=inference, **summarize(beats, bars)))
        except (OSError, ValueError, KeyError, TypeError, ZeroDivisionError, struct.error) as error:
            rows.append(dict(checkpoint=folder.parent.name, error=str(error), requiresReview=True))
    return rows


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("checkpoint_root", type=pathlib.Path)
    args = parser.parse_args()
    print(json.dumps(audit(args.checkpoint_root), sort_keys=True, indent=2))
