"""Compare an immediate unsynced Flux lift after prior playback on the same deck."""

from itertools import product
import json
from os import environ
from struct import iter_unpack
from subprocess import run
from sys import argv

from arm_hotcue_launch import arm, beat, deck, get, message, pair, put, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_playing_hotcue_keylock import TIMING
from arm_saved_loop_keylock import LIFT, PLAY, PREVIEW, SavedLoopKeyLock
from arm_scratch_release_cache import CLOCK, CONTROLLER, TAG, words
from compare_key_lock import ArchiveStretch, RATE
from saved_loop_host import expected_peer_sample


PRESS = 2 * RATE


def archive_release(replay, speed, locked, block, loop_frames):
    replay.prepare(speed, locked, False, True, block, PRESS)
    put(deck + 0x24, 2 * beat + round(loop_frames * 2 * beat / RATE), 0)
    archive = replay.archive
    prior = archive.allocate(0x500)
    archive.call(0x194030, prior, 2)
    put(prior + 0x134, 1 << 24)
    put(prior + 0x160, 1 << 24)
    engine = get(voice + 0x1C8)[0]
    voices = replay.voices
    put(engine + 0x18, prior, *voices)

    rate = speed if locked else 1
    for chunk in range(int(152000 / rate) // CHUNK_FRAMES, int(165000 / rate) // CHUNK_FRAMES + 1):
        replay.cache_block(int(locked and speed != 1), chunk, rate, TAG)

    start, stop = PRESS - 4096, PRESS - 1024
    start_beat = 20 * beat + round((start - PRESS) * 2 * beat / RATE)
    stop_beat = 20 * beat + round((stop - PRESS) * 2 * beat / RATE)
    put(CLOCK + 0x24, *words(start))
    archive.call(0x1791E0, voice, CLOCK, start_beat, 0, stack_args=(7 * beat, 0, 0))
    arm.mem_write(deck + 0xC1, b"\1")
    replay.voices = (prior, voices[0])
    for frame in range(start, stop, block):
        audio, _ = replay.mixer_pcm(frame, block, False)
    assert any(audio)
    put(CLOCK + 0x24, *words(stop))
    archive.call(0x181928, deck, CLOCK, stop_beat, 0)
    assert arm.mem_read(deck + 0xC1, 2) == b"\0\0"
    report = pair(*get(replay.position_report, 2))
    assert pair(*get(replay.clock_report, 2)) == stop and 154350 < report < 160000

    replay.voices = voices
    put(CLOCK + 0x24, *words(PRESS))
    archive.call(PREVIEW, deck, CLOCK, 20 * beat, 0, stack_args=(0, 0, 0, 0, 0))
    put(TIMING, CLOCK, 20 * beat, 0)
    put(message, 0xA6)
    archive.call(PLAY, CONTROLLER, CLOCK, TIMING + 4)
    archive.call(LIFT, CONTROLLER, message, TIMING)
    assert pair(*get(replay.position_report, 2)) == report
    assert get(CONTROLLER + 0xD8) == (0xFFFFFFFF,)
    source = round(replay.resume_beats[0] * RATE / (2 * beat))
    deadline = replay.installs[-1][0] - PRESS
    return {"source": source, "deadline": deadline, "prior_report": report}


def host_release(probe, speed, locked, block, loop_frames):
    rows = []
    expected_peer = expected_peer_sample(locked)
    for streamed in (0, 1):
        args = [probe, *map(str, (6, 1, 0, PRESS, 2 * RATE, streamed, 0)), "constant"]
        env = {**environ, "GENERIK_FIDELITY_CALLBACK_FRAMES": str(block),
               "GENERIK_FIDELITY_PROMOTED_LOOP_FRAMES": str(loop_frames),
               "GENERIK_FIDELITY_PROMOTED_RATE": str(speed), "GENERIK_FIDELITY_PRIOR_PREVIEW": "1"}
        if locked:
            env["GENERIK_FIDELITY_PROMOTED_KEYLOCK"] = "1"
        result = run(args, env=env, capture_output=True, check=True)
        left, peer = zip(*iter_unpack("<2f", result.stdout))
        assert all(sample == expected_peer for sample in peer)
        _, _, _, _, misses, pending, source, jump, _, _, loop = map(float, result.stderr.split())
        assert misses == 0 and pending == 1 and loop == 0
        rows.append((left, {"source": int(source), "deadline": round(jump * RATE / 2 - PRESS)}))
    assert rows[0] == rows[1], (speed, locked, block, loop_frames)
    return rows[0][1]


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = SavedLoopKeyLock(archive)
        rows = []
        for speed, locked, block, length in product((0.8, 1, 1.25, 1.5), (False, True), (64, 96, 128), (11025, 22050)):
            original = archive_release(replay, speed, locked, block, length)
            native = host_release(argv[2], speed, locked, block, length)
            rows.append(dict(speed=speed, key_lock=locked, block=block, loop_frames=length, archive=original,
                             native=native, matches=all(native[k] == original[k] for k in native)))
        print(json.dumps(rows, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
