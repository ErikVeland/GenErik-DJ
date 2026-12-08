"""Compare the original unsynced scratch resume entry with the native planner."""

import argparse
from ctypes import CDLL, c_bool, c_double
from itertools import product
import json
from pathlib import Path

from arm_hotcue_launch import get, pair, put, voice
from arm_s2mk2_release_voice import DECK_HANDLERS, ReleaseTiming
from arm_s2mk2_resume_position import NativeGridRelease
from arm_scratch_release_cache import CLOCK, words
from compare_key_lock import ArchiveStretch, float_word, word_float


def compare(replay, native, bpm, anchor, rate, locked, source, age):
    _, incoming = replay.prepare(True, locked, ReleaseTiming(source_frame=source, report_age=age, rate=rate))
    put(voice + 0xC4, float_word(bpm))
    put(voice + 0x160, *words(round(anchor * 10_000_000 / 44_100)))
    replay.dispatch(DECK_HANDLERS[0], 1)
    cache_entry = pair(*get(incoming + 0xC, 2))
    source_entry = cache_entry * (word_float(float_word(rate)) if locked else 1)
    case = dict(bpm=bpm, anchor=anchor, rate=rate, keylock=locked, report=source, age=age, cache_entry=cache_entry)
    for sample_rate in (44_100, 48_000):
        scale = sample_rate / 44_100
        result = native((source + age) * scale, sample_rate, bpm, anchor * scale, rate, locked)
        assert abs(result - source_entry * scale) < 1e-9, (case, sample_rate, result, source_entry)
    return case


def compare_deadline(replay, native, master, origin, elapsed):
    master = word_float(float_word(master))
    origin_frame, origin_tick = origin
    frame = origin_frame + elapsed
    phase = origin_tick / 4096 + elapsed * master / 2_646_000
    tick = round(phase * 4096)
    _, incoming = replay.prepare(True, False, ReleaseTiming(command_frame=frame, beat_tick=tick))
    put(CLOCK, *words(origin_frame), *words(origin_tick))
    put(CLOCK + 0x10, float_word(master))
    replay.dispatch(DECK_HANDLERS[0], 1)
    delay = pair(*get(incoming + 0x190, 2)) - frame
    case = dict(master=master, origin=origin, frame=frame, tick=tick, delay=delay)
    for output_rate in (44_100, 48_000):
        computed = native(phase, master, output_rate)
        assert computed == round(delay * output_rate / 44_100), (case, output_rate, computed)
    return case


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--host-library", type=Path, required=True)
    args = parser.parse_args()
    native = CDLL(str(args.host_library))
    entry = native.tdj_controller_unsynced_scratch_resume_frame
    entry.argtypes = [c_double] * 5 + [c_bool]
    entry.restype = c_double
    deadline = native.tdj_controller_unsynced_scratch_resume_delay
    deadline.argtypes = [c_double] * 3
    deadline.restype = c_double
    archive = ArchiveStretch(b"")
    try:
        replay = NativeGridRelease(archive)
        matrix = product((96, 107, 120, 150), (-1_373, 0, 6_147), (0.8, 1, 1.25), (False, True),
                         (-640, -272, 0, 10, 50_000, 299_500), (-128, 0, 127))
        cases = [compare(replay, entry, *inputs) for inputs in matrix]
        clocks = product((53, 57.3, 69.8, 77, 88, 90.1, 96, 107.232, 110, 117, 120, 124.2, 137, 145.2,
                          150, 158, 171.21, 199), ((0, 0), (10_501, -1_224), (22_457, 241), (100_011, 29_637)),
                         (1, 101, 1024, 1107, 2000, 24_021, 44_099, 88_100, 88_400, 92_017, 99_876,
                          101_755, 152_143, 991_013))
        deadlines = [compare_deadline(replay, deadline, *inputs) for inputs in clocks]
        print(json.dumps(dict(cases=cases, deadlines=deadlines), indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
