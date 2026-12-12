"""Compare cache-backed saved-loop audio in the offline GenErik transport probe."""

import argparse
from hashlib import sha256
from itertools import product
import json
from pathlib import Path
from subprocess import PIPE, run
import sys
from unittest.mock import patch
import wave

import numpy as np

from arm_key_lock_cache import CHUNK_FRAMES, OVERLAP_FRAMES, CacheReplay
from arm_key_lock_synthesis import cache_record
from arm_hotcue_launch import beat, deck
from arm_saved_loop_keylock import CLOCK, LOOP_OUT, ORIGIN, PREVIEW, SavedLoopKeyLock
from compare_native_key_lock_cache import native_records
from compare_saved_loop_stereo import (
    ArchiveStretch, POSTROLL, PROBE_FRAMES, RATE, RATES, StereoSavedLoop, compare_window, host_music, release_level,
)
from key_lock_source import cache_records


HERE = Path(__file__).resolve().parent
TRANSPORT = HERE.parents[1] / "Replica/Sources/CTDJTransport"
SLOW_RATES = (0.5, 0.625)


def source_pcm(wave_path):
    with wave.open(str(wave_path), "rb") as source:
        assert (source.getnchannels(), source.getsampwidth(), source.getframerate()) == (2, 2, RATE)
        pcm = source.readframes(PROBE_FRAMES)
    assert len(pcm) == PROBE_FRAMES * 4
    return pcm


def cache_path(folder, track, speed, variant):
    return folder / f"{track}-{speed}.{variant}.i32"


def prepare(folder, track, pcm, speed, native_library=None, first_preview_request=False):
    archive = ArchiveStretch(pcm)
    first = int(30_000 / speed) // CHUNK_FRAMES
    end = int(75_000 / speed) // CHUNK_FRAMES + 4
    if first_preview_request:
        preview = SavedLoopKeyLock(archive)
        chunks = []
        for delay in (0, 512):
            preview.prepare(speed, True, bool(delay), True, 64, ORIGIN + delay)
            archive.call(PREVIEW, deck, CLOCK, 20 * beat, 0, stack_args=(0, 0, 0, 0, 0))
            lead, loop_in = preview.source_requests()
            assert lead[1] < loop_in[1]
            chunks.append(max(0, lead[1]) // CHUNK_FRAMES)
        assert chunks[0] == chunks[1]
        first = chunks[0]
        last = int(np.ceil(LOOP_OUT / speed)) + 2 + POSTROLL
        end = (last + CHUNK_FRAMES - 1) // CHUNK_FRAMES
    worker = CacheReplay(archive)
    records = []
    try:
        for chunk in range(first, end):
            events = [("stretch", 0, chunk)]
            if chunk == first:
                events.insert(0, ("pre-roll", 0, chunk))
            expected = events if chunk == first or speed in RATES else None
            worker.read(chunk, speed, expected)
            records.append(cache_record(worker, chunk, speed)[1])
    finally:
        worker.close()
        archive.accelerate.close()
    if native_library:
        rebuilt, _ = native_records(native_library, pcm, first, speed, len(records))
    else:
        source = np.frombuffer(pcm, "<i2").reshape(-1, 2)
        rebuilt = list(cache_records(source, first, len(records), speed))
    errors = []
    for reference, candidate in zip(records, rebuilt, strict=True):
        samples = reference.astype(np.float64)
        error = float(np.linalg.norm(candidate - samples) / np.linalg.norm(samples))
        assert error < 5e-5, ("PCM-only cache", speed, error)
        errors.append(error)
    for label, frames in (("archive", records), ("model", rebuilt)):
        timeline = np.concatenate([record[:, :CHUNK_FRAMES] for record in frames[:-1]] + [frames[-1]], axis=1)
        cache_path(folder, track, speed, label).write_bytes(timeline.T.astype("<i4").tobytes())
    return dict(first_frame=first * CHUNK_FRAMES, records=len(records), largest_relative_error=max(errors))


def replace_once(source, original, replacement):
    assert source.count(original) == 1, original
    return source.replace(original, replacement, 1)


def cache_probe_source():
    source = (TRANSPORT / "TDJKeylock.cpp").read_text()
    for original, replacement in (
        ('#include "TDJKeylock.h"', '#include "TDJKeylock.h"\n#include "saved_loop_cache_fixture.h"'),
        ("    bool primed = false, seen = false;", "    bool primed = false, seen = false;\n    SavedLoopCacheCursor savedLoopCache;"),
        ("        primed = false;\n        seen = false;", "        primed = false;\n        seen = false;\n        savedLoopCache.reset();"),
        ("        bool target = enabled &&", "        savedLoopCache.reset();\n        bool target = enabled &&"),
        ("        ++read;\n        mix = target ?",
         "        ++read;\n        if (target)\n"
         "            savedLoopCache.replace(input.start, speed, input.loopStart, input.loopEnd, wetL, wetR);\n"
         "        mix = target ?"),
        ("        return new tdj_keylock(rate);", "        (void)savedLoopCacheFixture();\n        return new tdj_keylock(rate);"),
        ("    return static_cast<unsigned>(total);",
         "    p->savedLoopCache.replaceTail(static_cast<unsigned>(total), left, right);\n    return static_cast<unsigned>(total);"),
    ):
        source = replace_once(source, original, replacement)
    return source


def build_probes(folder):
    cached_source = folder / "TDJKeylock-cache-probe.cpp"
    cached_source.write_text(cache_probe_source())
    linear_source = folder / "TDJTransport-linear-probe.c"
    linear_source.write_text(replace_once(
        (TRANSPORT / "TDJTransport.c").read_text(),
        "            if (t->tail_count == t->length && !t->prepared_release) {\n                double gain = promoted_overlap_gain",
        "            if (false) {\n                double gain = promoted_overlap_gain",
    ))

    flags = ["-O3", "-I", TRANSPORT / "include", "-I", TRANSPORT, "-I", TRANSPORT / "Vendor", "-I", HERE]
    common = []
    for name in ("TDJStreaming", "TDJRecording", "TDJCallbackMetrics", "TDJKeylockDiagnostics", "transport_timing_probe"):
        src = HERE / f"{name}.c" if name == "transport_timing_probe" else TRANSPORT / f"{name}.c"
        output = folder / f"{name}.o"
        run(["xcrun", "clang", *flags, "-c", src, "-o", output], check=True)
        common.append(output)

    transport, transport_linear = folder / "TDJTransport.o", folder / "TDJTransport-linear.o"
    for path, output in ((TRANSPORT / "TDJTransport.c", transport), (linear_source, transport_linear)):
        run(["xcrun", "clang", *flags, "-c", path, "-o", output], check=True)

    native, cached = folder / "TDJKeylock.o", folder / "TDJKeylock-cache.o"
    for path, output in ((TRANSPORT / "TDJKeylock.cpp", native), (cached_source, cached)):
        run(["xcrun", "clang++", *flags, "-std=c++17", "-c", path, "-o", output], check=True)

    probes = {}
    for name, mixer, stretch in (("current", transport, native), ("cache", transport, cached), ("linear", transport_linear, cached)):
        output = folder / f"transport-{name}"
        run(["xcrun", "clang++", *common, mixer, stretch, "-framework", "Accelerate", "-o", output], check=True)
        probes[name] = output
    return probes


def cache_chunks(path, first):
    timeline = np.fromfile(path, dtype="<i4").reshape(-1, 2)
    count, tail = divmod(len(timeline), CHUNK_FRAMES)
    assert tail == OVERLAP_FRAMES
    return {
        first // CHUNK_FRAMES + index: tuple(channel.tobytes() for channel in
            timeline[index * CHUNK_FRAMES:index * CHUNK_FRAMES + CHUNK_FRAMES + OVERLAP_FRAMES].T)
        for index in range(count)
    }


def compare(reference, probes, path, manifests, block, verify_delivery=False, first_preview_request=False):
    folder, track = path.parent, path.stem
    for speed, synced, lift in product(manifests, (False, True), (16 * block, 42 * block)):
        archive, source, deadline = reference.music(speed, synced, True, block, lift)
        archive_hold, _, _ = reference.music(speed, synced, False, block, lift, through=deadline)
        assert all(play[:lift] == hold[:lift] for play, hold in zip(archive, archive_hold))
        boundary = max(lift, deadline - 255)
        windows = dict(preview=(lift - 256, lift), handoff=(boundary, boundary + 256),
                       settled=(boundary + 384, boundary + POSTROLL))
        case = dict(speed=speed, sync=synced, block=block, lift=lift, source=source, deadline=deadline,
                    reference_release_vs_hold=release_level(archive, archive_hold, *windows["handoff"]))
        variants = [("current", None, probes["current"])]
        if not first_preview_request:
            variants.extend((
                ("archive_cache", "archive", probes["cache"]),
                ("reconstructed_cache", "model", probes["cache"]),
                ("reconstructed_linear", "model", probes["linear"]),
            ))
        if verify_delivery or first_preview_request:
            variants.append(("published_preview", "model", probes["current"]))
        fixture_preview = None
        for label, variant, binary in variants:
            settings = dict(GENERIK_FIDELITY_CACHE_PCM32="", GENERIK_FIDELITY_CACHE_FIRST="",
                            GENERIK_FIDELITY_PUBLISHED_LOOP_PCM32="")
            if variant:
                key = "GENERIK_FIDELITY_PUBLISHED_LOOP_PCM32" if label == "published_preview" else "GENERIK_FIDELITY_CACHE_PCM32"
                settings[key] = str(cache_path(folder, track, speed, variant))
                settings["GENERIK_FIDELITY_CACHE_FIRST"] = str(manifests[speed]["first_frame"])
            with patch.dict("os.environ", settings):
                rendered, frame, due = host_music(binary, path, speed, synced, True, block, lift)
                held, _, _ = host_music(binary, path, speed, synced, False, block, lift)
            assert (frame, due) == (source, deadline)
            assert all(play[:lift] == hold[:lift] for play, hold in zip(rendered, held))
            if verify_delivery and not first_preview_request and label in ("reconstructed_cache", "published_preview"):
                start, end = windows["preview"]
                pcm = tuple(channel[start:end] for channel in rendered)
                if label == "reconstructed_cache":
                    fixture_preview = pcm
                else:
                    preview_difference = max(abs(sample - reference) for lane, expected in zip(pcm, fixture_preview, strict=True)
                                             for sample, reference in zip(lane, expected, strict=True))
                    assert preview_difference <= 1e-6, ("published preview PCM", speed, synced, lift, preview_difference)
                    case["published_preview_max_sample_difference"] = preview_difference
            release = {name: compare_window(archive, rendered, *span) for name, span in windows.items()}
            assert all(row["native_silent_frames"] == row["archive_silent_frames"] == 0 for row in release.values())
            if label == "published_preview":
                phases = ("preview", "handoff", "settled") if first_preview_request else ("handoff", "settled")
                for phase in phases:
                    error = release[phase]["level_difference_db"]
                    assert abs(error) <= 0.04, ("published release level", phase, speed, synced, lift, error)
            case[label] = dict(release=release, release_vs_hold=release_level(rendered, held, *windows["handoff"]))
        yield case


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("wave", type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--callback", type=int, choices=(64, 96, 128), default=64)
    parser.add_argument("--slow-rates", action="store_true", help="run the 0.5× and 0.625× replay cases")
    parser.add_argument("--native-cache-library", type=Path, help="use the compiled native cache for the candidate PCM")
    parser.add_argument("--verify-delivery", action="store_true", help="check the transport's published preview and release")
    parser.add_argument("--first-preview-request", action="store_true",
                        help="start the cache at TDJ1's first cold preview request")
    parser.add_argument("--prepare-rate", type=float, choices=RATES + SLOW_RATES, help=argparse.SUPPRESS)
    args = parser.parse_args()
    folder = args.output.resolve()
    folder.mkdir(parents=True, exist_ok=True)
    track = args.wave.stem
    pcm = source_pcm(args.wave)
    if args.prepare_rate is not None:
        data = prepare(folder, track, pcm, args.prepare_rate, args.native_cache_library, args.first_preview_request)
        print(json.dumps(data))
        return

    probes = build_probes(folder)
    manifests = {}
    candidate = ["--native-cache-library", args.native_cache_library.resolve()] if args.native_cache_library else []
    if args.first_preview_request:
        candidate.append("--first-preview-request")
    for speed in SLOW_RATES if args.slow_rates else RATES:
        result = run([sys.executable, Path(__file__).resolve(), args.archive.resolve(), args.wave.resolve(), "--output",
                      folder, "--prepare-rate", str(speed), *candidate], check=True, stdout=PIPE, text=True)
        manifests[speed] = json.loads(result.stdout)
    path = folder / f"{track}.pcm16"
    path.write_bytes(pcm)
    entries = {speed: cache_chunks(cache_path(folder, track, speed, "archive"), info["first_frame"])
               for speed, info in manifests.items()}
    archive = ArchiveStretch(pcm)
    try:
        cases = list(compare(StereoSavedLoop(archive, pcm, entries), probes, path, manifests, args.callback,
                             verify_delivery=args.verify_delivery, first_preview_request=args.first_preview_request))
    finally:
        archive.accelerate.close()
    print(json.dumps(dict(source_pcm_sha256=sha256(pcm).hexdigest(), cache=manifests, cases=cases), indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
