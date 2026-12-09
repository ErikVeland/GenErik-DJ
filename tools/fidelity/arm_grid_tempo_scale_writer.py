"""Replay S4 MK2 half and double tempo from the GUI to the shared clock."""

from itertools import product
import json

from arm_grid_tap_tempo import single
from arm_grid_tap_writer import TapWriterReplay
from arm_hotcue_launch import arm, get, message, pair, voice
from arm_s4mk2_grid_tempo import run


def main():
    rows = []
    for side, factor, companion, playing, loop in product(
        (0, 1), (0.5, 2), ("stopped", "synced", "unsynced"), (False, True), (False, True)
    ):
        old_bpm, master_bpm = 96, 128
        new_bpm = old_bpm * factor
        packet, = run(side + 1, old_bpm, factor)
        replay = TapWriterReplay(side, playing, companion, old_bpm, master_bpm, loop)
        source_before = replay.source_at(replay.voice_tick)
        clock_before = replay.clock_tick_at_update()
        edge_offsets = (0x1C, 0x24)
        loop_before = [replay.source_at(pair(*get(replay.selected + offset, 2))) for offset in edge_offsets]
        cue = pair(*get(replay.selected + 0x44, 2))
        arm.ctl_flush_tb()
        arm.mem_write(message, packet)
        replay.send_message()
        assert replay.writes == [(new_bpm, 1024)]
        clock = single(get(replay.clock + 0x10)[0])
        assert abs(replay.clock_tick_at_update() - clock_before) <= 1
        trace = {}
        if companion == "synced":
            assert clock == master_bpm
            assert [route["route"] for route in replay.routes] == ["tempo", "tempo"]
            assert [route["deck"] for route in replay.routes if route["same_track"]] == [side + 1]
        else:
            assert clock == master_bpm * factor
            assert replay.routes == [dict(route="clock", deck=side + 1, tick=replay.update_tick,
                                          bpm=new_bpm, old_clock=master_bpm, clock=clock)]
            half_tick = 300_000_000 / (4096 * new_bpm)
            if playing:
                source_after = replay.source_at(pair(*get(voice + 0x74, 2)))
                assert abs(source_after - source_before) <= half_tick + 1
                trace["voice_time"] = [source_before, source_after]
            else:
                assert replay.parked_time == cue
                trace["parked_time"] = cue
            if loop:
                loop_after = [replay.source_at(pair(*get(replay.selected + offset, 2))) for offset in edge_offsets]
                assert all(abs(new - old) <= half_tick + 1 for new, old in zip(loop_after, loop_before, strict=True))
                trace["loop_times"] = [loop_before, loop_after]
        rows.append(dict(side=side, factor=factor, playing=playing, companion=companion, loop=loop, clock=clock,
                         writes=replay.writes, routes=replay.routes, **trace))
    print(json.dumps(rows, indent=2))


if __name__ == "__main__":
    main()
