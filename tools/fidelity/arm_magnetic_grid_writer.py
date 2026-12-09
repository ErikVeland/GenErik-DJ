"""Replay the archived magnetic fitter's commits through TDJ1's grid writer."""

from itertools import product
import json
from pathlib import Path
import sys

from arm_grid_tap_tempo import single, word
from arm_grid_tap_write import call, conversions, words
from arm_grid_tap_writer import TapWriterReplay
from arm_hotcue_launch import arm, get, pair, put, root, stack, voice


def replay_fit(side, playing, companion, loop, old_bpm, commit):
    master_bpm = 128
    bpm, anchor = commit["bpm"], commit["anchor_ticks"]
    replay = TapWriterReplay(side, playing, companion, old_bpm, master_bpm, loop)
    clock_before = replay.clock_tick_at_update()
    source_before = replay.source_at(replay.voice_tick)
    cue = pair(*get(replay.selected + 0x44, 2))
    edges = (0x1C, 0x24) if loop else ()

    def loop_times():
        return [replay.source_at(pair(*get(replay.selected + edge, 2))) for edge in edges]

    loop_before = loop_times()
    low, high = words(anchor)
    put(stack, high)
    arm.ctl_flush_tb()
    patches = {**dict.fromkeys(replay.finish_hooks(), replay.bridge), **conversions}
    call(0x5BE8C, root, side + 1, word(bpm), low, patches=patches)
    assert replay.writes == [(bpm, anchor)]
    clock = single(get(replay.clock + 0x10)[0])
    clock_after = replay.clock_tick_at_update()
    trace = dict(side=side, playing=playing, companion=companion, loop=loop, old_bpm=old_bpm,
                 commit=commit, route=replay.routes, clock=clock, clock_ticks=[clock_before, clock_after])
    assert abs(clock_after - clock_before) <= 1
    if companion == "synced":
        assert clock == master_bpm
        assert [route["route"] for route in replay.routes] == ["tempo", "tempo"]
    else:
        assert clock == single(word(master_bpm * single(word(bpm / old_bpm))))
        assert [route["route"] for route in replay.routes] == ["clock"]
        half_tick = 300_000_000 / (4096 * bpm)
        loop_after = loop_times()
        assert all(abs(new - old) <= half_tick + 1 for new, old in zip(loop_after, loop_before, strict=True))
        trace["loop_times"] = [loop_before, loop_after]
        if playing:
            source_after = replay.source_at(pair(*get(voice + 0x74, 2)))
            assert abs(source_after - source_before) <= half_tick + 1
            trace["voice_time"] = [source_before, source_after]
        else:
            assert replay.parked_time == cue
            trace["parked_time"] = cue
    return trace


if __name__ == "__main__":
    fits = json.loads(Path(sys.argv[2]).read_text())
    scenarios = (("conflicting", 120), ("no_events", 96), ("straight", 120))
    rows = [dict(fit=name, **replay_fit(side, playing, companion, loop, bpm, fits[name]["commit"]))
            for (name, bpm), side, playing, companion, loop in product(
                scenarios, (0, 1), (False, True), ("stopped", "synced", "unsynced"), (False, True)
            )]
    print(json.dumps(rows, indent=2))
