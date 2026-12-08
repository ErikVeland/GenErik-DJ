"""Compare the saved-loop release request and PCM after Play takes over."""

import json
from itertools import product
from os import environ
from struct import iter_unpack
from subprocess import run
from sys import argv

from arm_native_stored_loop import create_restored_cue
from arm_playing_hotcue_render import beat, replay, sample_rate
from compare_saved_loop_audition import source_tag
from compare_transport_timing import FRAMES_PER_BEAT, ONSET_LEVEL


def host_release(probe, flux, delay, cue, lift, constant, block=128):
    # Match the archive's clock phase at preview launch, including when Sync is off.
    press = FRAMES_PER_BEAT - delay
    renders = []
    for streamed in (0, 1):
        args = [str(value) for value in (6 if flux else 5, 1, int(delay > 0), press, cue, streamed, lift)]
        process = run([probe, *args, *(["constant"] if constant else [])], capture_output=True, check=True,
                      env={**environ, "GENERIK_FIDELITY_CALLBACK_FRAMES": str(block)})
        audio, peer = map(tuple, zip(*iter_unpack("<2f", process.stdout)))
        assert all(sample == 0.0625 for sample in peer)
        position, low, high, launch, misses, pending, source, jump, queued, parked, loop = map(float, process.stderr.split())
        assert misses == 0 and bool(loop) != flux
        deadline = round((jump if pending else queued) * FRAMES_PER_BEAT - press) if flux else None
        request = source if pending else parked if flux else None
        renders.append((audio, {"source": request, "deadline": deadline, "loop_enabled": bool(loop),
                                "last_start": launch - press, "final_position": position, "loop_bounds": [low, high]}))
    assert renders[0] == renders[1]
    return renders[0]


def compare(probe, block=128):
    rows = []
    if block == 128:
        cases = ((0, 1), (0, 2), (0, 4), (0, 5), (0, 8), (0, 21), (512, 0), (512, 3), (512, 4), (512, 8),
                 (2048, 12), (2048, 15), (2048, 16), (2048, 24))
    else:
        cases = ((0, 1), (0, 2), (0, 768 // block), (384, 0), (384, 384 // block - 1), (384, 384 // block),
                 (384, 768 // block))
    record, seek, _ = create_restored_cue(0, 4 * beat, 5 * beat)
    cue = round(seek * sample_rate / 10_000_000)
    for (delay, callbacks), flux in product(cases, (False, True)):
        lift = callbacks * block
        mixed, outgoing, constant, constant_outgoing = [], [], [], []
        options = dict(preview_cue=record, delay=delay, play_release_callbacks=callbacks, launch_phase=0,
                       block_frames=block)
        archive = replay(True, seek, bool(delay), flux, **options, audio=mixed, outgoing_audio=outgoing)
        replay(True, seek, bool(delay), flux, **options, audio=constant, outgoing_audio=constant_outgoing,
               pcm_sample=lambda _: 0.125)
        native_audio, native = host_release(probe, flux, delay, cue, lift, False, block)
        native_constant, _ = host_release(probe, flux, delay, cue, lift, True, block)
        end = min(len(constant), len(native_constant))
        row = {"wait": delay, "lift": lift, "flux": flux, "archive": archive, "native": native,
               "compared_samples": end}
        rows.append(row)
        if not end:
            continue
        row["peak_constant_error"] = round(max(abs(a - b) for a, b in zip(constant, native_constant)), 6)
        settled = end - 1
        if constant[settled] > ONSET_LEVEL and native_constant[settled] > ONSET_LEVEL:
            row["settled_source_difference"] = round(source_tag(native_audio, native_constant, settled)
                                                     - source_tag(mixed, constant, settled), 3)
        if flux:
            incoming = [mix - tail for mix, tail in zip(constant, constant_outgoing)]
            row["archive_incoming_onset"] = next((lift + i for i, value in enumerate(incoming) if value > ONSET_LEVEL), None)
            row["archive_outgoing_end"] = next((lift + i for i in range(len(constant_outgoing) - 1, -1, -1)
                                                if constant_outgoing[i] > ONSET_LEVEL), None)
            row["archive_fade_floor"] = round(min(constant[:end]), 6)
            row["native_fade_floor"] = round(min(native_constant[:end]), 6)
    return rows


if __name__ == "__main__":
    print(json.dumps(compare(argv[2], int(argv[3]) if len(argv) > 3 else 128), indent=2))
