"""Compare Flux lift while a prepared saved-loop preview is still silent."""

from itertools import product
import json
from sys import argv

from arm_hotcue_launch import arm, beat, deck, get, message, pair, put
from arm_key_lock_cache import CHUNK_FRAMES
from arm_playing_hotcue_keylock import TIMING
from arm_saved_loop_keylock import LIFT, ORIGIN, PLAY, PREVIEW, SavedLoopKeyLock
from arm_scratch_release_cache import CLOCK, CONTROLLER, TAG, words
from compare_key_lock import ArchiveStretch, RATE
from saved_loop_host import host_release


def archive_case(replay, start_tick, span, speed, locked, sync, block, callbacks):
    delay = 512 if sync else 0
    launch = ORIGIN + delay
    replay.prepare(speed, locked, sync, True, block, launch)
    put(deck + 0x1C, start_tick, 0, start_tick + span, 0)
    for index, rate, tag in ((0, 1, TAG), (1, speed, TAG * 2)):
        for chunk in range(60000 // int(rate * CHUNK_FRAMES) + 1):
            replay.cache_block(index, chunk, rate, tag)

    archive = replay.archive
    archive.call(PREVIEW, deck, CLOCK, 20 * beat, 0, stack_args=(0, 0, 0, 0, 0))
    lift = ORIGIN + callbacks * block
    for frame in range(ORIGIN, lift, block):
        if any(replay.render(frame, block, False)):
            return None

    report = pair(*get(replay.position_report, 2))
    stamp = pair(*get(replay.clock_report, 2))
    put(CLOCK + 0x24, *words(lift))
    phase = 20 * beat + round((lift - launch) * beat * replay.clock_bpm / (60 * RATE))
    put(TIMING, CLOCK, phase, 0)
    put(message, 0xA6)
    archive.call(PLAY, CONTROLLER, CLOCK, TIMING + 4)
    archive.call(LIFT, CONTROLLER, message, TIMING)
    source = round(replay.resume_beats[-1] * RATE / (2 * beat))
    deadline = replay.installs[-1][0]
    assert get(CONTROLLER + 0xD8) == (0xFFFFFFFF,)

    release = []
    for frame in range(lift, max(lift, deadline) + 1024, block):
        release.extend(replay.render(frame, block, True))
    first = next((i + lift - ORIGIN for i, sample in enumerate(release) if sample), None)
    return dict(source=source, deadline=deadline - ORIGIN, first_audible=first, report_frame=report,
                report_time=stamp - ORIGIN if stamp else None)


def verify(rows):
    assert rows, "The silent preview replay did not produce any cases."
    for row in rows:
        archive, native = row["archive"], row["native"]
        assert native["deadline"] == archive["deadline"], row
        if archive["source"] < 0:
            assert native["source"] == row["loop_start"], row
        else:
            assert native["source"] == archive["source"], row
            assert row["first_audible"] == archive["first_audible"], row


def main():
    probe = argv[2]
    archive = ArchiveStretch(b"")
    try:
        replay = SavedLoopKeyLock(archive)
        cases = product((0, 16, 32), (beat // 2, beat), (0.8, 1, 1.25, 1.5), (False, True),
                        (False, True), (64, 96, 128), (1, 2, 3, 4, 5))
        rows = []
        for start_tick, span, speed, locked, sync, block, callbacks in cases:
            reference = archive_case(replay, start_tick, span, speed, locked, sync, block, callbacks)
            if reference is None:
                continue
            start = round(start_tick * RATE / (2 * beat))
            loop_frames = round((start_tick + span) * RATE / (2 * beat)) - start
            lift = callbacks * block
            pcm, native = host_release(probe, True, 512 if sync else 0, 2 * RATE, lift, True, block, loop_frames,
                                       rate=speed, key_lock=locked, loop_start=start)
            first = next((i + lift for i, sample in enumerate(pcm) if sample), None)
            rows.append(dict(loop_start=start, loop_frames=loop_frames, speed=speed, key_lock=locked, sync=sync,
                             block=block, lift=lift, archive=reference, native=native, first_audible=first))
        print(json.dumps(rows, indent=2))
        if "--verify" in argv[3:]:
            verify(rows)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
