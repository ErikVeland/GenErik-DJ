"""Compare archived Hotcue PCM and host audio on a shared callback clock."""

import json
from itertools import product
from struct import iter_unpack
from subprocess import run
from sys import argv

from arm_hotcue_launch import beat, run as archive_plan
from arm_play_stop import stop_case
from arm_playing_hotcue_render import loop_end, loop_start, replay, sample_rate, tagged_pcm


FRAMES_PER_BEAT = sample_rate // 2
ONSET_LEVEL = 0.001
TIMING_TOLERANCE_MS = 20


def first_change(audio, baseline=0):
    return next(index for index, sample in enumerate(audio) if abs(sample - baseline) > ONSET_LEVEL)


def host(probe, operation, loop, quantum, event, cue, length, *, constant=False):
    results = []
    for streamed in (0, 1):
        args = (int(operation), int(loop), quantum, event, cue, streamed, length)
        if constant:
            args += ("constant",)
        process = run([probe, *map(str, args)], capture_output=True, check=True)
        left, right = map(tuple, zip(*iter_unpack("<2f", process.stdout)))
        position, start, end, launch, misses = map(float, process.stderr.split())
        assert len(left) == length and misses == 0
        assert all(sample > ONSET_LEVEL for sample in right), "The reference deck dropped out."
        results.append((left, right, position, start, end, launch))
    assert results[0] == results[1], "Resident and streamed output or transport differed."
    return results[0]


def compare_previews(probe):
    cases = []
    for quantum, event in product((0, 0.25, 0.5, 1, 4), (21619, 43551)):
        cue = 3 * FRAMES_PER_BEAT
        position = round(cue / FRAMES_PER_BEAT * beat)
        clock = round(event / FRAMES_PER_BEAT * beat)
        if quantum:
            quantize = round(quantum * beat)
            clock_target, source = archive_plan(position, clock, quantize, True, True, False, quantize)
        else:
            clock_target, source = clock, position
        wait = round((clock_target - clock) * FRAMES_PER_BEAT / beat)
        archive = []
        replay(False, 0, quantum > 0, False, audio=archive, preview_launch=(wait, clock_target, source))
        pcm, _, _, _, _, launch = host(probe, False, False, quantum, event, cue, len(archive))
        original_onset = first_change(archive)
        host_onset = first_change(pcm)
        host_wait = int(launch) - event
        assert abs(host_wait - wait) <= 3, (quantum, event, host_wait, wait)
        error = abs((host_onset - host_wait) - (original_onset - wait)) * 1000 / sample_rate
        cases.append({
            "command": "stopped Hotcue", "quantize_beats": quantum, "event_frame": event,
            "tdj1_wait_frames": wait, "host_wait_frames": host_wait,
            "tdj1_onset_frame": original_onset, "host_onset_frame": host_onset, "error_ms": error,
        })
    return cases


def compare_seeks(probe):
    cases = []
    for loop, ticks in product((False, True), (12500059, 14990000, 15000000, 20000059)):
        archive = []
        replay(loop, ticks, False, False, audio=archive)
        cue = round(ticks * sample_rate / 10_000_000)
        pcm, _, _, start, end, _ = host(probe, True, loop, 0, 512, cue, len(archive))
        baseline = tagged_pcm(46300 + 511)
        original_onset = first_change(archive)
        host_onset = first_change(pcm, baseline)
        error = abs(host_onset - original_onset) * 1000 / sample_rate
        cases.append({
            "command": "playing Hotcue", "loop_enabled": loop, "cue_frame": cue,
            "tdj1_onset_frame": original_onset, "host_onset_frame": host_onset,
            "host_loop_frames": [start, end], "error_ms": error,
        })

    archive = []
    cue = 55125
    replay(False, 12500059, False, False, audio=archive)
    pcm, _, _, _, _, _ = host(probe, True, False, 0, 512, cue, len(archive))
    # Check consecutive tags after both fades settle. The original ramp begins
    # 255 frames before the cue. GenErik's crossfade starts at the cue.
    settled = 384
    first_original = round((archive[settled] - 0.125) * (1 << 20))
    first_host = round((pcm[settled] - 0.125) * (1 << 20))
    assert first_original == cue - 254 + settled, (first_original, first_host, archive[settled], pcm[settled])
    assert all(abs(archive[settled + index] - tagged_pcm(first_original + index)) < 1e-7
               for index in range(128))
    assert all(abs(pcm[settled + index] - tagged_pcm(first_host + index)) < 1e-7
               for index in range(128))
    source = {"cue_frame": cue, "output_frame": settled, "tdj1_source_frame": first_original,
              "host_source_frame": first_host, "distance_frames": first_host - first_original,
              "tdj1_loop_frames": [loop_start, loop_end]}
    return cases, source


def compare_stop(probe):
    cases = []
    for synced, frame in product((False, True), (22049, 22050, 22051, 44101, 123456)):
        _, ticks = stop_case(synced, True, frame, 120.0)
        original = ticks * sample_rate / 10_000_000
        _, _, parked, _, _, _ = host(probe, 2, False, float(synced), frame, 0, 128)
        cases.append({"sync": synced, "boundary_frame": frame, "tdj1_parked_frame": original,
                      "host_parked_frame": parked, "distance_frames": abs(original - parked)})
    return cases


if __name__ == "__main__":
    previews = compare_previews(argv[2])
    seeks, source = compare_seeks(argv[2])
    cases = previews + seeks
    peak = max(case["error_ms"] for case in cases)
    result = {"cases": cases, "peak_error_ms": peak, "tolerance_ms": TIMING_TOLERANCE_MS,
              "source_alignment": source, "stop_cases": compare_stop(argv[2])}
    print(json.dumps(result, indent=2))
    raise SystemExit(0 if peak <= TIMING_TOLERANCE_MS else 3)
