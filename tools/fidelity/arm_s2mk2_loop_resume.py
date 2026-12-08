"""Verify the no-Flux scratch resume cue on either side of Loop Out."""

import argparse
from ctypes import CDLL, c_bool, c_double
from itertools import product
import json
from math import trunc
from pathlib import Path

from arm_hotcue_launch import arm, beat, deck, get, pair, put, voice
from arm_s2mk2_active_loop import signed_remainder
from arm_s2mk2_release_voice import DECK_HANDLERS, ReleaseTiming
from arm_s2mk2_resume_position import NativeGridRelease
from arm_scratch_release_cache import words
from compare_key_lock import ArchiveStretch, float_word, word_float


def compare(replay, native, bpm, anchor, length, rate, locked, synced, offset):
    origin = round(anchor * 10_000_000 / 44_100)
    beat_time = 600_000_000 / bpm
    lo = trunc((origin + trunc(2 * beat_time)) * 44_100 / 10_000_000 + 0.5)
    hi = trunc((origin + trunc((2 + length / beat) * beat_time)) * 44_100 / 10_000_000 + 0.5)
    report = hi + offset
    timing = ReleaseTiming(source_frame=report, synced=synced, rate=rate)
    _, incoming = replay.prepare(True, locked, timing)
    put(voice + 0xC4, float_word(bpm))
    put(voice + 0x160, *words(origin))
    arm.mem_write(deck + 0x15, b"\1")
    arm.mem_write(voice + 0x144, b"\1")
    bounds = (*words(2 * beat), *words(2 * beat + length))
    put(deck + 0x1C, *bounds)
    put(voice + 0x1B4, *bounds)
    replay.dispatch(DECK_HANDLERS[0], 1)
    entry = pair(*get(incoming + 0xC, 2))
    source_entry = entry * (word_float(float_word(rate)) if locked else 1)
    case = dict(bpm=bpm, anchor=anchor, loop=[lo, hi], report=report, rate=rate,
                keylock=locked, synced=synced, cache_entry=entry)
    for sample_rate in (44_100, 48_000):
        scale = sample_rate / 44_100
        planned = native(report * scale, sample_rate, bpm, anchor * scale, rate, locked, synced, lo * scale, hi * scale)
        assert abs(planned - source_entry * scale) < 1e-9, (case, sample_rate, planned, source_entry)
    return case


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--host-library", type=Path, required=True)
    args = parser.parse_args()
    library = CDLL(str(args.host_library))
    native = library.tdj_controller_loop_scratch_resume_frame
    native.argtypes = [c_double] * 5 + [c_bool, c_bool, c_double, c_double]
    native.restype = c_double
    archive = ArchiveStretch(b"")
    archive.imports[0x5D05CC] = signed_remainder
    try:
        replay = NativeGridRelease(archive)
        inputs = product((96, 120, 137.5), (-1373, 0, 6147), (beat // 4, beat), (0.8, 1, 1.25),
                         (False, True), (False, True), (-516, -514, -513, -512, -511, -510, -507, -132, -1, 0, 1, 32))
        cases = [compare(replay, native, *case) for case in inputs]
        print(json.dumps(dict(cases=cases), indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
