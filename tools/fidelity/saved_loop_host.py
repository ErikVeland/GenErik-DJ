"""Run prepared saved-loop release cases on the native transport probe."""

from os import environ
from struct import iter_unpack, pack, unpack
from subprocess import run


FRAMES_PER_BEAT = 22050


def varispeed_loop_seam(loop_frames, delay, speed):
    preview_start = max(0, delay - 255)
    return preview_start + (loop_frames + int(255 / speed)) / speed


def expected_peer_sample(key_lock):
    """Return the peer level on the cue bus for Key Lock, or on master otherwise."""
    level = 0.0625 * (0.85 if key_lock else 1)
    return unpack("<f", pack("<f", level))[0]


def host_release(probe, flux, delay, cue, lift, constant, block=128, loop_frames=FRAMES_PER_BEAT, rate=1, key_lock=False, loop_start=None):
    # Match the archive's clock phase at preview launch, including when Sync is off.
    clock_frames_per_beat = FRAMES_PER_BEAT / rate if delay else FRAMES_PER_BEAT
    clock_beats = 2 if rate != 1 and delay else 1
    press = round(clock_frames_per_beat * clock_beats) - delay
    expected_peer = expected_peer_sample(key_lock)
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
        assert all(sample == expected_peer for sample in peer)
        position, low, high, launch, misses, pending, source, jump, queued, parked, loop = map(float, process.stderr.split())
        assert misses == 0 and bool(loop) != flux
        deadline = round((jump if pending else queued) * clock_frames_per_beat - press) if flux else None
        request = source if pending else parked if flux else None
        renders.append((audio, {"source": request, "deadline": deadline, "loop_enabled": bool(loop),
                                "last_start": launch - press, "final_position": position, "loop_bounds": [low, high]}))
    assert renders[0] == renders[1], "Resident and streamed output differ."
    return renders[0]
