"""Measure the first audible source frame of a prepared saved-loop preview."""

import json
from itertools import product
from sys import argv

from arm_native_stored_loop import create_restored_cue
from arm_playing_hotcue_render import beat, replay, sample_rate
from compare_transport_timing import FRAMES_PER_BEAT, first_change, host


def source_tag(tagged, constant, frame):
    source_frame = (tagged[frame] / constant[frame] - 1) * (2 ** 17)
    return round(source_frame, 3)


def onset(tagged, constant, wait):
    frame = first_change(constant)
    return {"audible_offset": frame - wait, "source_frame": source_tag(tagged, constant, frame)}


def compare(probe):
    rows = []
    for start, flux, delay in product((2 * beat + beat // 4, 4 * beat), (False, True), (0, 64, 255, 431)):
        cue, seek, _ = create_restored_cue(0, start, start + beat)
        cue_frame = round(seek * sample_rate / 10_000_000)
        press = FRAMES_PER_BEAT - delay
        quantum = int(delay > 0)
        archive, archive_constant = [], []
        archived = replay(True, seek, bool(quantum), flux, preview_cue=cue, delay=delay, audio=archive)
        replay(True, seek, bool(quantum), flux, preview_cue=cue, delay=delay,
               audio=archive_constant, pcm_sample=lambda _: 0.125)

        operation = 4 if flux else 3
        pcm, peer, parked, low, high, launch = host(probe, operation, True, quantum, press, cue_frame, len(archive))
        constant, *_ = host(probe, operation, True, quantum, press, cue_frame, len(archive), constant=True)
        assert all(sample == 0.0625 for sample in peer)
        assert abs(launch - press - delay) <= 1, (quantum, press, launch, delay)
        assert [low, high] == [bound * FRAMES_PER_BEAT for bound in archived["loop_beats"]]
        assert abs(parked - archived["parked_time"] * sample_rate / 10_000_000) <= 1
        original = onset(archive, archive_constant, delay)
        native = onset(pcm, constant, launch - press)
        settled = delay + 512
        rows.append({"cue_frame": cue_frame, "flux": flux, "sync": bool(quantum), "wait_frames": delay,
                     "archive": original, "native": native, "native_minus_archive_source_frames":
                         round(native["source_frame"] - original["source_frame"], 3),
                     "archive_settled_frame": source_tag(archive, archive_constant, settled),
                     "native_settled_frame": source_tag(pcm, constant, settled),
                     "parked_frame": parked, "loop_bounds": [low, high]})
    return rows


if __name__ == "__main__":
    print(json.dumps(compare(argv[2]), indent=2))
