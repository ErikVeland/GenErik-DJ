"""Compare the synced S2 MK2 release with the native host planner."""

import argparse
from ctypes import CDLL, c_bool, c_double
from itertools import product
import json
from pathlib import Path

from arm_hotcue_launch import arm, get, pair, put, voice
from arm_scratch_release_cache import CLOCK, words
from arm_s2mk2_resume_position import NativeGridRelease
from arm_s2mk2_release_voice import DECK_HANDLERS, ReleaseTiming
from compare_key_lock import ArchiveStretch, float_word, word_float


def run(replay, handler, bpm, anchor, master, source, tick, keylock, flux=False, clock=(0, 0)):
    rate = word_float(float_word(master / bpm))
    frames_per_beat = 44100 * 60 / master
    clock_frame, clock_tick = clock
    command = clock_frame + round((tick - clock_tick) * frames_per_beat / 4096)
    timing = ReleaseTiming(source_frame=source, command_frame=command, beat_tick=tick,
                           rate=rate, synced=True, flux=flux)
    outgoing, incoming = replay.prepare(True, keylock, timing)
    put(CLOCK, *words(clock_frame), *words(clock_tick))
    put(CLOCK + 0x10, float_word(master))
    put(voice + 0xC4, float_word(bpm))
    put(voice + 0x160, *words(round(anchor * 10_000_000 / 44100)))
    replay.dispatch(handler, 1)
    assert get(incoming + 0x1C0)[0] == 18
    entry = pair(*get(incoming + 0xC, 2))
    boundary = pair(*get(incoming + 0x190, 2))
    assert boundary == pair(*get(outgoing + 0x198, 2))
    assert [request[3] for request in replay.requests] == [5, 3]
    assert [request[1] for request in replay.requests] == [source + 512, entry]
    return dict(handler=hex(handler), bpm=bpm, anchor=anchor, master=master, source=source,
                tick=tick, keylock=keylock, flux=flux, archive_boundary=boundary, archive_cache_entry=entry,
                rate=rate, command=command, clock=clock)


def compare_host(case, source_entry, deadline):
    source = source_entry(case["source"], 44100, case["bpm"], case["anchor"], case["rate"], case["keylock"])
    source_error = abs(source - case["archive_cache_entry"] * (case["rate"] if case["keylock"] else 1))
    clock_frame, clock_tick = case["clock"]
    beat = clock_tick / 4096 + (case["command"] - clock_frame) / (44100 * 60 / case["master"])
    boundary = case["command"] + deadline(beat, case["master"], 44100)
    assert source_error < 1e-9, (case, source)
    assert boundary == case["archive_boundary"], (case, boundary, beat)
    case.update(host_boundary=boundary, host_source_entry=source, source_error=source_error)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--host-library", type=Path, required=True)
    args = parser.parse_args()
    native = CDLL(str(args.host_library))
    source_entry = native.tdj_controller_synced_scratch_resume_frame
    source_entry.argtypes = [c_double] * 5 + [c_bool]
    source_entry.restype = c_double
    deadline = native.tdj_controller_synced_scratch_resume_delay
    deadline.argtypes = [c_double] * 3
    deadline.restype = c_double
    archive = ArchiveStretch(b"")
    try:
        replay = NativeGridRelease(archive)
        main_cases = product((96, 120, 150), (-1373, 0, 4000), (110, 120), (0, 5000, 50000, 50500, 90000),
                             (16383, 16384, 17407, 17408, 18431, 18432, 18433), (False, True))
        cases = [run(replay, DECK_HANDLERS[0], *inputs) for inputs in main_cases]
        for handler, tick, locked in product(DECK_HANDLERS, (16384, 17408), (False, True)):
            pair_cases = [run(replay, handler, 96, 0, 120, 50000, tick, locked, flux) for flux in (False, True)]
            assert all(pair_cases[0][key] == pair_cases[1][key] for key in ("archive_boundary", "archive_cache_entry"))
            cases.extend(pair_cases)
        for clock, tick, locked in product(((23255, 241), (16300, -1224)), (16384, 17408, 18433), (False, True)):
            cases.append(run(replay, DECK_HANDLERS[0], 107, 6_147, 124, 50_000, tick, locked, clock=clock))
        for anchor, source, locked in product((0, 13_781), range(6_368, 6_382), (False, True)):
            cases.append(run(replay, DECK_HANDLERS[0], 96, anchor, 120, source, 16384, locked))
        for case in cases:
            compare_host(case, source_entry, deadline)
        print(json.dumps(dict(cases=cases), indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
