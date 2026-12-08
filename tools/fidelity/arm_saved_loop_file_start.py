"""Replay saved-loop preview and Flux lift near frame zero with the archived mixer."""

from itertools import product
import json
from math import ceil

from arm_hotcue_launch import arm, beat, deck, get, message, pair, put
from arm_key_lock_cache import CHUNK_FRAMES
from arm_playing_hotcue_keylock import TIMING
from arm_saved_loop_keylock import SavedLoopKeyLock, ORIGIN, PLAY, LIFT, PREVIEW
from arm_scratch_release_cache import CLOCK, CONTROLLER, TAG, words
from compare_key_lock import ArchiveStretch, RATE


def measure(replay, tick, speed, locked, sync, flux, block):
    delay = 512 if sync else 0
    launch = ORIGIN + delay
    replay.prepare(speed, locked, sync, flux, block, launch)
    put(deck + 0x1C, tick, 0, tick + beat, 0)
    for index, rate, tag in ((0, 1, TAG), (1, speed, TAG * 2)):
        for chunk in range(ceil(RATE / rate / CHUNK_FRAMES)):
            replay.cache_block(index, chunk, rate, tag)

    replay.archive.call(PREVIEW, deck, CLOCK, 20 * beat, 0, stack_args=(0, 0, 0, 0, 0))
    preview_requests = replay.source_requests()
    assert len(preview_requests) == 2
    entry = pair(*get(replay.voices[0] + 0xC, 2))
    assert entry == preview_requests[0][1]
    lift = ORIGIN + ceil((delay + 1024) / block) * block
    preview = []
    for frame in range(ORIGIN, lift, block):
        preview.extend(replay.render(frame, block, False))
    first_audible = next(index for index, sample in enumerate(preview) if sample)

    put(CLOCK + 0x24, *words(lift))
    phase = 20 * beat + round((lift - launch) * beat * replay.clock_bpm / (60 * RATE))
    put(TIMING, CLOCK, phase, 0)
    put(message, 0xA6)
    replay.archive.call(PLAY, CONTROLLER, CLOCK, TIMING + 4)
    replay.archive.call(LIFT, CONTROLLER, message, TIMING)
    assert arm.mem_read(deck + 0x15, 1) == bytes((not flux,))
    assert get(CONTROLLER + 0xD8) == (0xFFFFFFFF,)
    lift_requests = replay.source_requests()[2:]
    assert len(lift_requests) == int(flux)
    deadline = replay.installs[-1][0] if flux else None
    source = round(replay.resume_beats[0] * RATE / (2 * beat)) if flux else None
    release = []
    for frame in range(lift, max(lift, deadline or lift) + 1024, block):
        release.extend(replay.render(frame, block, flux))
    assert min(release) > 0

    return dict(loop_tick=tick, loop_start=round(tick * RATE / (2 * beat)), rate=speed, key_lock=locked,
                sync=sync, flux=flux, block=block, wait=delay, lift=lift - ORIGIN, preview_entry=entry,
                first_audible=first_audible, preview_requests=preview_requests, release_requests=lift_requests,
                release_source=source, release_deadline=deadline - ORIGIN if flux else None,
                minimum_release_pcm=min(release))


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = SavedLoopKeyLock(archive)
        params = product((0, 16, 32, 48, 64, 96), (0.8, 1.25), (False, True), (False, True), (False, True), (64, 128))
        print(json.dumps([measure(replay, *case) for case in params], indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
