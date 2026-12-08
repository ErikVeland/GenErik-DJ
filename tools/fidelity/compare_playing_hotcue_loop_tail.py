"""Check playing Hotcue source tags around the first loop wrap."""

import json
from itertools import product
from math import ceil
from sys import argv

from arm_playing_hotcue_render import loop_end, replay, sample_rate, tagged_pcm
from compare_transport_timing import host


def compare(probe, block=128):
    rows = []
    for offset in (-257, -256, -129, -128, -127, -45, -44, -2, -1, 0):
        cue = loop_end + offset
        archive = []
        result = replay(True, round(cue * 10_000_000 / sample_rate), False, False, audio=archive,
                        outgoing_audio=[], block_frames=block, playing_callbacks=768 // block)
        wrap = next(index * block for index, (frame, _) in enumerate(result["reads"]) if frame < result["first_read"])
        pcm, _, cursor, _, _, _ = host(probe, True, True, 0, 512, cue, len(archive))
        settled = ceil(256 / block) * block
        expected_frame = cue - 254 + settled
        for index in range(settled, wrap):
            expected = tagged_pcm(expected_frame + index - settled)
            assert abs(archive[index] - expected) < 1e-7, (offset, index, archive[index], expected)
            assert abs(pcm[index] - expected) < 1e-7, (offset, index, pcm[index], expected)
        # GenErik retains its short loop-seam smoothing.
        assert pcm[wrap] == pcm[wrap - 1] and pcm[wrap + 1] < pcm[wrap], (offset, wrap)
        for index in range(wrap + 90, len(archive)):
            assert abs(pcm[index] - archive[index]) < 1e-7, (offset, index, pcm[index], archive[index])
        assert cursor == result["cursors"][-1] + 1, (offset, cursor, result["cursors"])
        rows.append({"cue": cue, "wrap_output_frame": wrap, "host_cursor": cursor,
                     "pre_wrap_samples": wrap - settled, "post_smoothing_samples": len(archive) - wrap - 90})
    result = {"sample_rate": sample_rate, "callback_frames": block, "cases": rows}
    if block == 128:
        result["steady_rate_cases"] = compare_steady_rates(probe)
    return result


def compare_steady_rates(probe):
    rows = []
    block = 128
    for rate, offset in product((0.5, 0.8, 1.25, 1.5), (-129, -45, -1, 0)):
        cue = loop_end + offset
        archive = []
        result = replay(True, round(cue * 10_000_000 / sample_rate), False, False,
                        audio=archive, playback_rate=rate, outgoing_audio=[], playing_callbacks=9)
        wrap = next(index * block for index, (frame, _) in enumerate(result["reads"]) if frame < result["first_read"])
        pcm, _, _, _, _, _ = host(probe, True, True, 0, 512, cue, len(archive), steady_rate=rate)
        first_falling_sample = next(index for index in range(256, len(pcm) - 1)
                                    if pcm[index + 1] < pcm[index] - 3e-6)
        assert first_falling_sample == wrap, (rate, offset, first_falling_sample, wrap)
        error = max(abs(actual - expected) for actual, expected in zip(pcm[wrap + 90:], archive[wrap + 90:]))
        assert error < 1e-7, (rate, offset, error)
        rows.append({"rate": rate, "cue": cue, "wrap_output_frame": wrap, "settled_error": error})
    return rows


if __name__ == "__main__":
    print(json.dumps(compare(argv[2], int(argv[3]) if len(argv) > 3 else 128), indent=2))
