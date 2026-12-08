"""Compare the archive's playing Hotcue voice and host transport at source boundaries."""

import json
from itertools import product
from sys import argv

from arm_playing_hotcue_render import loop_end, loop_start, replay, sample_rate
from compare_transport_timing import host


def compare(probe):
    block = 128
    cues = (0, 1, 100, 254, 255, 256, loop_start - 1, loop_start, loop_start + 1,
            55125, loop_end - 44, loop_end - 1, loop_end, loop_end + 1)
    cases = []
    for loop, cue in product((False, True), cues):
        archive_pcm = []
        seek = round(cue * 10_000_000 / sample_rate)
        reference = replay(loop, seek, False, False, audio=archive_pcm)
        for sync, flux in ((True, False), (False, True), (True, True)):
            pcm = []
            assert replay(loop, seek, sync, flux, audio=pcm) == reference
            assert pcm == archive_pcm

        entry = reference["entry"]
        assert reference["reported_positions"][0] == entry
        incoming_counts = [
            sum(sample != 0 for sample in archive_pcm[start:start + block])
            for start in range(0, len(archive_pcm), block)
        ]
        pcm, _, host_position, _, _, _ = host(probe, True, loop, 0, 512, cue, len(archive_pcm))
        cases.append({
            "loop": loop, "cue": cue, "archive": reference,
            "archive_incoming_samples": incoming_counts, "host_position": host_position,
            "host_last_tag": round((pcm[-1] - 0.125) * (1 << 20)),
            "host_silent_samples": sum(sample == 0 for sample in pcm),
        })

    def case(loop, cue):
        return next(row for row in cases if row["loop"] == loop and row["cue"] == cue)

    assert case(False, 0)["archive_incoming_samples"][:3] == [0, 0, 128]
    assert case(False, 254)["archive_incoming_samples"][:2] == [0, 128]
    assert case(False, 255)["archive_incoming_samples"][:2] == [127, 128]
    assert case(True, loop_end)["archive"]["cursors"][1:3] == [loop_end + 1, loop_start + 129]
    assert case(True, loop_end - 1)["archive"]["cursors"][2:4] == [loop_end + 128, loop_start + 256]
    assert case(True, loop_end + 1)["archive"]["entry"] == loop_start
    rate_cases = []
    for rate in (0.5, 0.8, 1.0, 1.25, 2.0):
        pcm = []
        result = replay(False, 12_500_000, False, False, audio=pcm, playback_rate=rate)
        assert result["first_read"] == 55125 - 255
        assert result["reported_positions"] == [max(result["entry"], cursor) for cursor in result["cursors"]]
        assert all(sample > 0 for sample in pcm[1:])
        rate_cases.append({"rate": rate, **result})

    return {"sample_rate": sample_rate, "callback_frames": block, "cases": cases, "archive_rate_cases": rate_cases}


if __name__ == "__main__":
    print(json.dumps(compare(argv[2]), indent=2))
