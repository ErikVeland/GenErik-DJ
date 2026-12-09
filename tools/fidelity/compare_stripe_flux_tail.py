"""Compare the isolated outgoing Flux loop with GenErik's terminal fade."""

import json
import os
from itertools import product
from math import floor
from struct import iter_unpack
from subprocess import check_output
from sys import argv

from arm_stripe_flux_file_end import StripeFluxFileEnd
from compare_key_lock import ArchiveStretch


CAPTURE = 1024
HOST_PRE_TAP = 128


def host_capture(binary, block, tempo, mode="terminal-stripe-flux"):
    settings = dict(os.environ, GENERIK_FIDELITY_CALLBACK_FRAMES=str(block),
                    GENERIK_FIDELITY_TERMINAL_TEMPO=str(tempo))
    pcm = check_output([binary, mode, str(CAPTURE)], env=settings)
    left = [left for left, _ in iter_unpack("<ff", pcm)]
    assert len(left) == HOST_PRE_TAP + CAPTURE
    plateau = left[HOST_PRE_TAP - 1]
    assert plateau > 0
    return [sample / plateau for sample in left[HOST_PRE_TAP:]]


def measure(levels):
    first_fade = next(frame for frame, level in enumerate(levels) if level < 0.995)
    last_audible = max(frame for frame, level in enumerate(levels) if abs(level) > 0.001)
    return dict(first_fade=first_fade, first_silent=last_audible + 1,
                gain_256=levels[256], gain_384=levels[384])


def compare(probe, host, verify_match):
    results = []
    for block, tempo in product((64, 96, 128), (70, 90, 100, 119, 120, 121, 150, 180, 200)):
        tape = probe.replay(block, past_end=True, waits_for_bar=True, outgoing_capture=CAPTURE,
                            reference_tempo=tempo)
        outgoing = tape["outgoing"]
        tdj_levels = measure(outgoing)
        ticks = floor(0.012 * tempo * 4096 / 60 + 0.5)
        release = floor(ticks * 44100 * 60 / (4096 * tempo)) - 255
        assert tape["release_frame"] == release
        assert tdj_levels["first_fade"] == release + 1
        assert tdj_levels["first_silent"] == release + 255
        assert all(abs(outgoing[release + index] - (1 - (index + 1) / 256)) < 0.002
                   for index in range(255))
        assert max(abs(level) for level in outgoing[release + 260:]) < 0.001
        row = dict(block=block, tempo=tempo, archive=tdj_levels, release_frame=release, archive_pcm=outgoing)
        if tempo == 120 or verify_match and 60 * 44100 % tempo == 0:
            gen_erik = host_capture(host, block, tempo)
            difference = max(abs(a - b) for a, b in zip(outgoing, gen_erik))
            row.update(gen_erik=measure(gen_erik), gen_erik_pcm=gen_erik,
                       max_gain_difference=difference)
            if verify_match:
                assert difference < 0.002, (block, tempo, difference)
                assert measure(gen_erik)["first_silent"] == tdj_levels["first_silent"]
                if tempo == 120:
                    wrapped = host_capture(host, block, tempo, "terminal-stripe-flux-wrap")
                    wrap_difference = max(abs(a - b) for a, b in zip(outgoing, wrapped))
                    assert wrap_difference < 0.002, (block, wrap_difference)
                    row.update(wrapped_gen_erik_pcm=wrapped, max_wrap_gain_difference=wrap_difference)
        results.append(row)
    return results


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        print(json.dumps(compare(StripeFluxFileEnd(archive), argv[2], "--verify-match" in argv[3:]), indent=2))
    finally:
        archive.accelerate.close()
