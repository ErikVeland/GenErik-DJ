"""Measure the outgoing and incoming archive voices during a playing Hotcue."""

from itertools import product
import json
from sys import argv

from arm_playing_hotcue_render import loop_end, loop_start, replay, sample_rate
from compare_transport_timing import host


LEVEL = 0.125


def archive_mix(loop, cue, block):
    outgoing, mixed = [], []
    seek = round(cue * 10_000_000 / sample_rate)
    result = replay(loop, seek, False, False, audio=mixed, outgoing_audio=outgoing, block_frames=block,
                    pcm_sample=lambda _: LEVEL)
    incoming = [mix - old for mix, old in zip(mixed, outgoing)]
    expected_fade = [LEVEL * max(0, 255 - index) / 256 for index in range(len(outgoing))]
    assert outgoing == expected_fade
    assert all(sample >= 0 for sample in incoming)
    wrap = next((index * block for index, (frame, _) in enumerate(result["reads"])
                 if loop and frame < result["first_read"]), None)
    return {
        "first_read": result["first_read"],
        "incoming_onset": next(index for index, sample in enumerate(incoming) if sample > 0),
        "first_loop_wrap": wrap,
        "silent_samples": [index for index, sample in enumerate(mixed) if sample == 0],
        "minimum_gain": min(mixed) / LEVEL,
        "outgoing": outgoing,
        "incoming": incoming,
        "mixed": mixed,
    }


def compare(probe):
    cases = []
    cues = (0, 100, 254, 255, loop_start, 55125, loop_end - 1, loop_end, loop_end + 1)
    for block, loop, cue in product((64, 96, 128), (False, True), cues):
        archive = archive_mix(loop, cue, block)
        if loop or cue >= 255:
            assert archive["incoming_onset"] == 1 and not archive["silent_samples"]
        if not loop and cue == 0:
            first_incoming = {64: 256, 96: 288, 128: 256}[block]
            assert archive["incoming_onset"] == first_incoming
            assert archive["silent_samples"] == list(range(255, first_incoming))
        row = {"block_frames": block, "loop": loop, "cue": cue, "archive": archive}
        if block == 128:
            pcm, _, _, _, _, _ = host(probe, True, loop, 0, 512, cue, len(archive["mixed"]), constant=True)
            if loop or cue >= 255:
                wrap = archive["first_loop_wrap"]
                for index, (actual, expected) in enumerate(zip(pcm, archive["mixed"])):
                    smoothing = wrap is not None and wrap <= index < wrap + 90
                    tolerance = LEVEL / 256 + 1e-5 if smoothing else 1e-5
                    assert abs(actual - expected) < tolerance, (loop, cue, index, actual, expected)
            else:
                assert all(sample > LEVEL * 0.99 for sample in pcm), (cue, min(pcm))
            row["host_minimum_gain"] = min(pcm) / LEVEL
        cases.append(row)
    return {"sample_rate": sample_rate, "constant_source": LEVEL, "cases": cases}


if __name__ == "__main__":
    print(json.dumps(compare(argv[2]), indent=2))
