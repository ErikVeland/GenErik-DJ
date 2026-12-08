"""Compare the saved-loop release request and PCM after Play takes over."""

import json
from itertools import product
from math import ceil
from os import environ
from pathlib import Path
from struct import iter_unpack
from subprocess import run
from sys import argv

from arm_native_stored_loop import create_restored_cue
from arm_playing_hotcue_render import beat, replay, sample_rate
from compare_saved_loop_audition import source_tag
from compare_transport_timing import FRAMES_PER_BEAT, ONSET_LEVEL


def host_release(probe, flux, delay, cue, lift, constant, block=128, loop_frames=FRAMES_PER_BEAT, rate=1, key_lock=False, loop_start=None):
    # Match the archive's clock phase at preview launch, including when Sync is off.
    clock_frames_per_beat = FRAMES_PER_BEAT / rate if delay else FRAMES_PER_BEAT
    clock_beats = 2 if rate != 1 and delay else 1
    press = round(clock_frames_per_beat * clock_beats) - delay
    renders = []
    for streamed in (0, 1):
        args = [str(value) for value in (6 if flux else 5, 1, int(delay > 0), press, cue, streamed, lift)]
        fixture_env = {**environ, "GENERIK_FIDELITY_CALLBACK_FRAMES": str(block),
                       "GENERIK_FIDELITY_PROMOTED_LOOP_FRAMES": str(loop_frames),
                       "GENERIK_FIDELITY_PROMOTED_RATE": str(rate)}
        if loop_start is not None:
            fixture_env["GENERIK_FIDELITY_LOOP_START"] = str(loop_start)
        if key_lock:
            fixture_env["GENERIK_FIDELITY_PROMOTED_KEYLOCK"] = "1"
        process = run([probe, *args, *(["constant"] if constant else [])], capture_output=True, check=True,
                      env=fixture_env)
        audio, peer = map(tuple, zip(*iter_unpack("<2f", process.stdout)))
        assert all(sample == 0.0625 for sample in peer)
        position, low, high, launch, misses, pending, source, jump, queued, parked, loop = map(float, process.stderr.split())
        assert misses == 0 and bool(loop) != flux
        deadline = round((jump if pending else queued) * clock_frames_per_beat - press) if flux else None
        request = source if pending else parked if flux else None
        renders.append((audio, {"source": request, "deadline": deadline, "loop_enabled": bool(loop),
                                "last_start": launch - press, "final_position": position, "loop_bounds": [low, high]}))
    assert renders[0] == renders[1], "Resident and streamed output differ."
    return renders[0]


def standard_cases(block):
    if block == 128:
        return ((0, 1), (0, 2), (0, 4), (0, 5), (0, 8), (0, 21), (512, 0), (512, 3), (512, 4), (512, 8),
                (2048, 12), (2048, 15), (2048, 16), (2048, 24))
    return ((0, 1), (0, 2), (0, 768 // block), (384, 0), (384, 384 // block - 1), (384, 384 // block),
            (384, 768 // block))


def seam_cases(block, rate):
    offsets = (-ceil(384 / block), -2, -1, 0, 1)
    for span, delay, offset in product((beat // 2, beat), (0, 512), offsets):
        loop_frames = round(FRAMES_PER_BEAT * span / beat)
        preview_start = max(0, delay - 255)
        seam = preview_start + (loop_frames + int(255 / rate)) / rate
        yield span, delay, int(seam // block) + offset, True


def release_cases(block, seam, varispeed):
    for rate in (0.8, 1.25, 1.5) if varispeed else (1,):
        if seam:
            cases = seam_cases(block, rate)
        elif varispeed:
            cases = ((beat, delay, callbacks, flux)
                     for delay, callbacks, flux in product((0, 512), (5, 8, 21), (False, True)))
        else:
            cases = ((beat, delay, callbacks, flux)
                     for (delay, callbacks), flux in product(standard_cases(block), (False, True)))
        for span, delay, callbacks, flux in cases:
            yield span, delay, callbacks, flux, rate


def compare(probe, block=128, seam=False, varispeed=False):
    rows = []
    record, seek, _ = create_restored_cue(0, 4 * beat, 5 * beat)
    cue = round(seek * sample_rate / 10_000_000)
    for span, delay, callbacks, flux, rate in release_cases(block, seam, varispeed):
        lift = callbacks * block
        loop_frames = round(FRAMES_PER_BEAT * span / beat)
        mixed, outgoing, constant, constant_outgoing = [], [], [], []
        options = dict(preview_cue=record, delay=delay, play_release_callbacks=callbacks, launch_phase=0,
                       block_frames=block, span=span, prepared_rate=rate)
        archive = replay(True, seek, bool(delay), flux, **options, audio=mixed, outgoing_audio=outgoing)
        replay(True, seek, bool(delay), flux, **options, audio=constant, outgoing_audio=constant_outgoing,
               pcm_sample=lambda _: 0.125)
        native_audio, native = host_release(probe, flux, delay, cue, lift, False, block, loop_frames, rate)
        native_constant, _ = host_release(probe, flux, delay, cue, lift, True, block, loop_frames, rate)
        end = min(len(constant), len(native_constant))
        row = {"wait": delay, "lift": lift, "flux": flux, "loop_frames": loop_frames, "rate": rate,
               "archive": archive, "native": native,
               "compared_samples": end}
        rows.append(row)
        if not end:
            continue
        row["peak_constant_error"] = round(max(abs(a - b) for a, b in zip(constant, native_constant)), 6)
        settled = end - 1
        if constant[settled] > ONSET_LEVEL and native_constant[settled] > ONSET_LEVEL:
            row["settled_source_difference"] = round(source_tag(native_audio, native_constant, settled)
                                                     - source_tag(mixed, constant, settled), 3)
            if varispeed:
                earlier = settled - 256
                row["native_rate"] = (source_tag(native_audio, native_constant, settled)
                                      - source_tag(native_audio, native_constant, earlier)) / 256
        if flux:
            incoming = [mix - tail for mix, tail in zip(constant, constant_outgoing)]
            row["archive_incoming_onset"] = next((lift + i for i, value in enumerate(incoming) if value > ONSET_LEVEL), None)
            row["archive_outgoing_end"] = next((lift + i for i in range(len(constant_outgoing) - 1, -1, -1)
                                                if constant_outgoing[i] > ONSET_LEVEL), None)
            row["archive_fade_floor"] = round(min(constant[:end]), 6)
            row["native_fade_floor"] = round(min(native_constant[:end]), 6)
            if seam:
                first = row["archive_incoming_onset"] - lift
                last = min(end - 1, row["archive_outgoing_end"] - lift)
                differences = [(abs(source_tag(native_audio, native_constant, frame)
                                    - source_tag(mixed, constant, frame)), frame)
                               for frame in range(first, last + 1)
                               if min(constant[frame], native_constant[frame]) > ONSET_LEVEL]
                if differences:
                    peak, index = max(differences)
                    row["overlap_tag_peak"] = round(peak, 3)
                    row["overlap_peak_offset_from_deadline"] = lift + index - archive["deadline"]
                for offset in (128, 32):
                    frame = archive["deadline"] - lift - offset
                    if 0 <= frame < end and min(constant[frame], native_constant[frame]) > ONSET_LEVEL:
                        row[f"source_difference_before_deadline_{offset}"] = round(
                            source_tag(native_audio, native_constant, frame) - source_tag(mixed, constant, frame), 3)
    return rows


def compare_cache_replay(probe, archive_path):
    rows = []
    for archive in json.loads(Path(archive_path).read_text()):
        audio, native = host_release(probe, archive["flux"], archive["wait"], 2 * sample_rate,
                                     archive["lift"], True, archive["block"],
                                     rate=archive["rate"], key_lock=archive["key_lock"])
        rows.append({"archive": archive, "native": native, "minimum_gen_erik_pcm": min(audio),
                     "source_matches": native["source"] == archive["release_source"],
                     "deadline_matches": native["deadline"] == archive["release_deadline"]})
    return rows


def verify_seams(rows):
    assert rows, "The seam replay did not produce any cases."
    for row in rows:
        archive, native = row["archive"], row["native"]
        assert (native["source"], native["deadline"]) == (archive["source"], archive["deadline"]), row
        assert row["native_fade_floor"] > 0, row
        assert abs(row["settled_source_difference"]) < 1, row
        assert row["overlap_tag_peak"] < 1, row


if __name__ == "__main__":
    if len(argv) > 4 and argv[3] == "--cache-replay":
        print(json.dumps(compare_cache_replay(argv[2], argv[4]), indent=2))
    else:
        options = argv[4:]
        verify = "--verify-seam" in options
        rows = compare(argv[2], int(argv[3]) if len(argv) > 3 else 128,
                       "--seam" in options or verify, "--varispeed" in options)
        if verify:
            verify_seams(rows)
        print(json.dumps(rows, indent=2))
