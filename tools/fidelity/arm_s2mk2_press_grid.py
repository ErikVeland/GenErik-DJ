"""Compare the original platter press on beatgrids with a displaced origin."""

import argparse
from csv import DictReader
from ctypes import CDLL, c_double
from itertools import product
import json
from pathlib import Path
import subprocess

from arm_hotcue_launch import arm, deck, entries as clock_entries, get, message, pair, put, voice
from arm_s2mk2_press_file_start import FileStartPress
from arm_s2mk2_release_voice import DECK_HANDLERS, ReleaseTiming
from arm_s2mk2_scratch_press import PRESS, RATE, SOURCE_LENGTH, press_entry
from arm_scratch_release_cache import CONTROLLER, REPLY, words
from compare_key_lock import ArchiveStretch, float_word


class GridPress(FileStartPress):
    def measure_entry(self, bpm, anchor, report, rate, keylock, synced, age=0):
        self.held = False
        self.prepare_mixer(ReleaseTiming(rate=rate), keylock, SOURCE_LENGTH, 0)
        self.warm_cache(int(keylock), pair(*get(self.outgoing + 0xC, 2)), rate if keylock else 1)
        arm.mem_write(deck + 0xBC, b"\1")
        self.render(RATE, 128)
        self.render(RATE + 128, 128)
        put(voice + 0xC4, float_word(bpm))
        put(voice + 0x160, *words(round(anchor * 10_000_000 / RATE)))
        arm.mem_write(deck + 0x14, bytes((synced, 0, 0)))
        frame = RATE + 256
        self.set_clock(frame)
        put(self.outgoing + 0xC, *words(round(report / (rate if keylock else 1))))
        put(self.mixer + 0x1C20, *words(report))
        put(self.mixer + 0x3C20, *words(frame - age))
        put(message, PRESS)
        self.requests.clear()
        self.archive.call(DECK_HANDLERS[0], CONTROLLER, message, clock_entries, REPLY)
        entry = pair(*get(self.incoming + 0xC, 2))
        case = dict(bpm=bpm, anchor=anchor, report=report, rate=rate, keylock=keylock, synced=synced, age=age, entry=entry)
        assert entry == press_entry(report, bpm, anchor), case
        assert [request[1] for request in self.requests] == [entry, entry + 255], case
        return case


def compare_audio(case, binary, streamed):
    args = [case["report"], case["block"], case["rate"], int(streamed), case["bpm"], case["anchor"]]
    output = subprocess.check_output([str(binary), "--scratch-press-grid", *map(str, args)], text=True)
    rows = list(DictReader(output.splitlines()))
    expected_frames = 8 * case["block"]
    assert len(rows) == expected_frames
    audio_error = cursor_error = 0
    for row in rows:
        callback = case["rows"][int(row["callback"])]
        expected = callback["mixed"][int(row["frame"])] / case["plateau"]
        audio_error = max(audio_error, abs(float(row["gain"]) - expected))
        cursor_error = max(cursor_error, abs(float(row["cursor"]) - max(0, callback["after"])))
    assert audio_error < 0.00004 and cursor_error < 1, (args, audio_error, cursor_error)
    return dict(streamed=streamed, frames=expected_frames, audio_error=audio_error, cursor_error=cursor_error)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--host-library", type=Path, required=True)
    parser.add_argument("--native", type=Path, required=True)
    args = parser.parse_args()
    library = CDLL(str(args.host_library))
    native = library.tdj_controller_scratch_press_frame
    native.argtypes = [c_double] * 4
    native.restype = c_double
    archive = ArchiveStretch(b"")
    probe = GridPress(archive)
    try:
        geometry = product((96, 107.25, 120, 150), (-1373, 0, 6147), (0, 10, 100, 254, 256, 6140, 6147, 6150, 50000),
                           (0.8, 1.25), (False, True), (False, True))
        entries = [probe.measure_entry(*inputs) for inputs in geometry]
        for bpm, anchor, report, age in product((96, 150), (-1373, 6147), (0, 254, 6150, 50000), (-128, 127)):
            entries.append(probe.measure_entry(bpm, anchor, report, 1, False, False, age))
        for case in entries:
            for sample_rate in (RATE, 48_000):
                scale = sample_rate / RATE
                result = native(case["report"] * scale, sample_rate, case["bpm"], case["anchor"] * scale)
                assert abs(result - case["entry"] * scale) < 1e-9, (case, sample_rate, result)
        audio = []
        for report, block, rate, bpm, anchor in product((0, 10, 254, 256, 6147), (64, 127, 128), (-0.5, 0.5),
                                                         (96, 150), (-1373, 6147)):
            case = probe.measure_at_start(report, block, rate, bpm, anchor)
            case.update(bpm=bpm, anchor=anchor)
            case["native"] = [compare_audio(case, args.native, streamed) for streamed in (False, True)]
            audio.append(case)
        print(json.dumps(dict(entries=entries, audio=audio), indent=2))
    finally:
        probe.close()
        archive.accelerate.close()


if __name__ == "__main__":
    main()
