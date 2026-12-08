"""Measure attack timing and stereo energy in both deck stretch renderers."""

import argparse
import ctypes as C
from hashlib import sha256
import json
from math import ceil, exp, isfinite, log10, sqrt
from pathlib import Path
from random import Random
from struct import pack, unpack
import wave

from arm_key_lock_cache import CHUNK_FRAMES
from compare_key_lock import ArchiveStretch, BLOCK, BLOCKS, RATE, SOURCE_FRAMES, float_word, render_gen, word_float


SPEEDS = (0.6, 0.8, 1.25, 1.4)
ATTACKS = tuple(range(34_000, 105_000, 5_500))
HOP = 64


def attack_fixture():
    samples = [0] * (2 * SOURCE_FRAMES)
    noise = Random(836)
    for index, start in enumerate(ATTACKS):
        for offset in range(300):
            common = noise.uniform(-1, 1)
            envelope = (1 - exp(-offset / 8)) * exp(-offset / 58)
            gains = (0.8, 0.45) if index % 2 == 0 else (0.45, 0.8)
            for channel, gain in enumerate(gains):
                isolated = noise.uniform(-1, 1)
                value = round(10_000 * envelope * gain * (0.7 * common + 0.3 * isolated))
                delay = 9 if channel == index % 2 else 0
                samples[2 * (start + offset + delay) + channel] = value
    return pack(f"<{len(samples)}h", *samples)


def read_excerpt(path):
    with wave.open(str(path), "rb") as source:
        assert (source.getnchannels(), source.getsampwidth(), source.getframerate()) == (2, 2, RATE)
        pcm = source.readframes(SOURCE_FRAMES)
    assert len(pcm) == SOURCE_FRAMES * 4
    return pcm


def stereo_metrics(channels):
    left, right = channels
    assert len(left) == len(right) and all(map(isfinite, (*left, *right)))
    ll = sum(sample * sample for sample in left)
    rr = sum(sample * sample for sample in right)
    lr = sum(a * b for a, b in zip(left, right))
    assert min(ll, rr, ll + rr - 2 * lr, ll + rr + 2 * lr) > 0
    return {
        "left_rms": sqrt(ll / len(left)),
        "right_rms": sqrt(rr / len(right)),
        "left_over_right_db": 10 * log10(ll / rr),
        "side_over_mid_db": 10 * log10((ll + rr - 2 * lr) / (ll + rr + 2 * lr)),
        "correlation": lr / sqrt(ll * rr),
    }


def energy_envelope(channels, source_start, speed, count):
    left, right = channels
    values = []
    for offset in range(0, count, HOP):
        start = round(source_start + offset * speed)
        end = round(source_start + min(count, offset + HOP) * speed)
        energy = sum(a * a + b * b for a, b in zip(left[start:end], right[start:end]))
        values.append(sqrt(energy / (end - start)))
    return values


def envelope_alignment(source, output):
    comparisons = []
    for lag in range(-24, 25):
        pairs = [(source[i], output[i + lag]) for i in range(24, len(source) - 24)]
        source_mean = sum(a for a, _ in pairs) / len(pairs)
        output_mean = sum(b for _, b in pairs) / len(pairs)
        products = [(a - source_mean, b - output_mean) for a, b in pairs]
        energy_product = sum(a * a for a, _ in products) * sum(b * b for _, b in products)
        comparisons.append((sum(a * b for a, b in products) / sqrt(energy_product), lag))
    correlation, lag = max(comparisons)
    return {"lag_frames": lag * HOP, "correlation": correlation}


def attack_metrics(channels, source_start, speed, event_frames):
    left, right = channels
    results = {}
    for event in event_frames:
        expected = (event - source_start) / speed
        first, last = round(expected) - 1400, round(expected) + 1400
        assert 0 <= first < last <= len(left)
        powers = [a * a + b * b for a, b in zip(left[first:last], right[first:last])]
        total = sum(powers)
        assert total > 0
        centroid = sum((first + i) * energy for i, energy in enumerate(powers)) / total
        cumulative, edges = 0, []
        for index, power in enumerate(powers):
            cumulative += power
            while len(edges) < 2 and cumulative >= total * (0.05, 0.95)[len(edges)]:
                edges.append(first + index)
        results[event] = {
            "centroid_offset_frames": centroid - expected,
            "energy_90_width_frames": edges[1] - edges[0],
            "early_energy_fraction": sum(powers[:round(expected) - first]) / total,
        }
    return results


def compare(pcm, archive, library, synthetic, warm_chunks):
    signed = unpack(f"<{SOURCE_FRAMES * 2}h", pcm)
    flattened = [sample / 32768 for sample in signed]
    source = flattened[::2], flattened[1::2]
    native_pcm = (C.c_float * len(flattened))(*flattened)
    for ratio in SPEEDS:
        speed = word_float(float_word(ratio))
        measured_chunk = round(29_000 / (CHUNK_FRAMES * speed))
        chunk = measured_chunk - warm_chunks
        skip = warm_chunks * CHUNK_FRAMES
        blocks = BLOCKS + ceil(skip / BLOCK)
        archived, setup = archive.render(speed, chunk, blocks)
        first_read = setup["preroll_source_reads"][0][0]
        assert first_read == int(chunk * CHUNK_FRAMES * speed)
        native = render_gen(str(library), native_pcm, speed, first_read, True, blocks)
        count = BLOCK * BLOCKS
        start = first_read + skip * speed
        events = [frame for frame in ATTACKS if 1401 < (frame - start) / speed < count - 1401] if synthetic else []
        ideal = energy_envelope(source, start, speed, count)
        paths = {}
        for name, output in (("archive", archived), ("native", native)):
            channels = [channel[skip:skip + count] for channel in output]
            assert all(len(channel) == count for channel in channels)
            paths[name] = {
                "stereo": stereo_metrics(channels),
                "envelope": envelope_alignment(ideal, energy_envelope(channels, 0, 1, count)),
                "attacks": attack_metrics(channels, start, speed, events),
            }
        yield dict(speed=speed, chunk=chunk, warm_frames=skip, source_start=start, output_frames=count,
                   archive_setup=setup, **paths)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--keylock-library", required=True, type=Path)
    parser.add_argument("--source", type=Path, help="First 122,880 frames of a 44.1 kHz stereo signed 16-bit WAV")
    parser.add_argument("--warm-chunks", type=int, choices=range(5), default=0)
    args = parser.parse_args()
    pcm = read_excerpt(args.source) if args.source else attack_fixture()
    archive = ArchiveStretch(pcm)
    try:
        cases = list(compare(pcm, archive, args.keylock_library, synthetic=args.source is None,
                             warm_chunks=args.warm_chunks))
    finally:
        archive.accelerate.close()
    print(json.dumps({"source_pcm_sha256": sha256(pcm).hexdigest(), "sample_rate": RATE, "cases": cases}, indent=2))


if __name__ == "__main__":
    main()
