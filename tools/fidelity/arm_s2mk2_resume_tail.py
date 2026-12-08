"""Measure the continuing scratch fade when the replacement reaches EOF."""

from itertools import product
import json

from arm_s2mk2_release_voice import ReleaseTiming
from arm_s2mk2_resume_end import EndReport
from compare_key_lock import ArchiveStretch


def measure(replay, length, synced, lock, rate, block, poll_every):
    timing = ReleaseTiming(source_frame=length - 500, synced=synced, rate=rate)
    case = replay.render_at_end(length, timing, lock, block, poll_every)
    cache_speed = rate if lock else 1
    output_speed = 1 if lock else rate
    playable = (length / cache_speed - case["planned_cache_frame"]) / output_speed
    blocks = case["blocks"]
    first = max(case["first_callback"], case["planned_boundary"])
    if not 0 < playable < 512:
        return None
    last_incoming = max(row["last_incoming_sample"] for row in blocks if row["last_incoming_sample"] is not None)
    last_outgoing = max(row["last_outgoing_sample"] for row in blocks if row["last_outgoing_sample"] is not None)
    last_audible = max(row["last_audible_sample"] for row in blocks if row["last_audible_sample"] is not None)
    stop_index = next(index for index, report in enumerate(case["reports"]) if report and report["file_end"])
    stopped_at = blocks[stop_index]["output"] + block
    assert last_incoming <= first + playable + 2, case
    assert last_audible >= last_outgoing >= first + 254, case
    if playable < 248:
        assert last_outgoing > last_incoming, case
    return dict(file_frames=length, synced=synced, key_lock=lock, rate=rate, block=block, poll_every=poll_every,
                planned_entry=case["planned_cache_frame"], playable_output_frames=playable,
                first=first, last_incoming=last_incoming, last_outgoing=last_outgoing,
                last_audible=last_audible, stopped_at=stopped_at,
                stop_source_report=case["reports"][stop_index]["source_report"])


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = EndReport(archive)
        cases = []
        for length, sync, lock, rate, block in product(
            (297_620, 300_000), (False, True), (False, True), (0.8, 1, 1.25), (64, 128, 256)
        ):
            pair = [measure(replay, length, sync, lock, rate, block, every) for every in (1, 3)]
            if pair[0] is not None:
                assert pair[1] is not None
                cases.extend(pair)
            else:
                assert pair[1] is None
        print(json.dumps(dict(cases=cases), indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
