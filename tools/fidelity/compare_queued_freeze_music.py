"""Compare a queued TDJ1 Freeze waveform with the app's isolated stereo cue bus."""

import argparse
import json
from pathlib import Path
from struct import iter_unpack
from subprocess import check_output
import sys
import wave

from arm_hotcue_launch import beat, get, pair
from arm_queued_freeze_waveform import __file__ as controller_replay
from arm_scrolling_freeze_pad_mix import OUTPUT_FRAME, PREROLL
from compare_freeze_pad_drag import PCM_SCALE, SOURCE_FRAMES, archive_stretch_records, differences
from compare_freeze_pad_onset import OnsetMixer
import compare_key_lock
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float


CUE_GAIN = 0.85


def first_audible(audio):
    return next(index for index, (left, right) in enumerate(audio) if left or right)


def compare(captures, excerpt, mixer, block, speed, deadline, source, target):
    _, renderers, render = mixer.prepare_preview(block, source_beat=source, target_beat=target)
    renderer = renderers[0]
    start = pair(*get(renderer + 0x190, 2)) - OUTPUT_FRAME
    assert start == deadline - PREROLL
    audio = [sample for begin in range(0, deadline + 1024, block)
             for sample in render(OUTPUT_FRAME + begin)[-1]]
    reference = [(left / PCM_SCALE, right / PCM_SCALE) for left, right in audio]
    cursor = pair(*get(renderer + 0xC, 2)) * mixer.playback_rate
    first = first_audible(reference)
    assert first == start + 1
    for prepared in (True, False):
        rows = [row for row in captures if (row["excerpt"], row["block"], row["speed"], row["prepared"])
                == (excerpt, block, speed, prepared)]
        assert len(rows) == 2 and {row["streamed"] for row in rows} == {False, True}
        assert all(row["deadline"] == deadline for row in rows)
        resident, streamed = (row["pcm"] for row in rows)
        assert resident == streamed and len(resident) == len(reference)
        host_first = first_audible(resident)
        candidate = [(left / CUE_GAIN, right / CUE_GAIN) for left, right in resident]
        entry = None
        entry_hold = None
        settled = differences(reference[deadline + 64:], candidate[deadline + 64:])
        assert rows[0]["sourceFrame"] == rows[1]["sourceFrame"]
        cursor_delta = rows[0]["sourceFrame"] - cursor
        assert abs(cursor_delta) < 0.001, (excerpt, speed, block, prepared, cursor_delta)
        if prepared:
            entry = differences(reference[start:deadline + 1], candidate[start:deadline + 1])
            entry_hold = differences(reference[deadline + 1:deadline + 128], candidate[deadline + 1:deadline + 128])
            assert host_first == first
            assert all(window["relative_rms"] < 1e-5 for window in (entry, entry_hold, settled)), (entry, entry_hold, settled)
        else:
            assert deadline <= host_first <= deadline + 2
        print(json.dumps(dict(excerpt=excerpt, speed=speed, block=block, prepared=prepared,
                              deadline=deadline, archive_first=first, host_first=host_first,
                              cursor_delta=cursor_delta, entry=entry, entry_hold=entry_hold, settled=settled)), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive")
    parser.add_argument("captures", type=Path)
    parser.add_argument("excerpts", nargs="+", type=Path)
    args = parser.parse_args()
    command, target, source = json.loads(check_output([sys.executable, controller_replay, args.archive, "--controller"], text=True))
    cue = round(source * RATE / (2 * beat))
    captures = json.loads((args.captures / "captures.json").read_text())
    for row in captures:
        row["pcm"] = list(iter_unpack("<2f", (args.captures / row["pcm"]).read_bytes()))
    compare_key_lock.SOURCE_FRAMES = SOURCE_FRAMES
    archive = ArchiveStretch(b"")
    mixer = OnsetMixer(archive)
    mixer.key_lock = True
    mixer.base_tick = command
    try:
        for excerpt in args.excerpts:
            with wave.open(str(excerpt), "rb") as reader:
                assert (reader.getnchannels(), reader.getsampwidth(), reader.getframerate()) == (2, 2, RATE)
                archive.pcm = reader.readframes(SOURCE_FRAMES)
            assert len(archive.pcm) == SOURCE_FRAMES * 4
            mixer.samples = list(iter_unpack("<hh", archive.pcm))
            for speed in (0.8, 1.25):
                mixer.playback_rate = word_float(float_word(speed))
                mixer.stretched = archive_stretch_records(mixer, cue)
                for block in (64, 128, 256):
                    compare(captures, excerpt.name, mixer, block, speed, 2411, source, target)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
