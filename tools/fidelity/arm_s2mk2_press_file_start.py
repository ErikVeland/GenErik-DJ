"""Verify the S2 MK2 scratch press before the first readable source sample."""

import argparse
from csv import DictReader
from itertools import product
import json
from pathlib import Path

from arm_hotcue_launch import arm, beat, deck, entries, get, message, pair, put, regs, voice
from arm_s2mk2_mixer_release import CACHE_READ
from arm_s2mk2_release_voice import DECK_HANDLERS, ReleaseTiming
from arm_s2mk2_scratch_press import PRESS, RATE, SOURCE_LENGTH, PlayingPress, press_entry
from arm_scratch_release_cache import CLOCK, CONTROLLER, REPLY, words
from compare_key_lock import ArchiveStretch, float_word


class FileStartPress(PlayingPress):
    def mixer_bridge(self, cpu, address, size, data):
        super().mixer_bridge(cpu, address, size, data)
        if address == CACHE_READ and self.renderer == self.incoming:
            self.reads.append(pair(cpu.reg_read(regs[1]), cpu.reg_read(regs[2])))

    def set_clock(self, frame):
        put(CLOCK + 0x24, *words(frame))
        put(get(CONTROLLER + 4)[0] + 0x24, *words(frame))
        put(entries, CLOCK, 4 * beat + round((frame - RATE) * beat / (RATE / 2)), 0)

    def start_press(self, report, block, bpm=120, anchor=0):
        self.held, self.gain_updates, self.pending_gain, self.gain_samples = False, [], None, 0
        self.prepare_mixer(ReleaseTiming(rate=1), False, SOURCE_LENGTH, 0)
        self.warm_cache(0, pair(*get(self.outgoing + 0x0C, 2)), 1)
        self.warm_cache(0, 0, 1)
        arm.mem_write(deck + 0xBC, b"\1")
        for offset in range(0, 1024, block):
            _, warm, _ = self.render(RATE + offset, block)
        first = RATE + ((1023 // block) + 1) * block
        self.set_clock(first)
        if bpm != 120 or anchor:
            put(voice + 0xC4, float_word(bpm))
            put(voice + 0x160, *words(round(anchor * 10_000_000 / RATE)))
        put(self.outgoing + 0x0C, *words(report))
        put(self.mixer + 0x1C20, *words(report))
        put(self.mixer + 0x3C20, *words(first))
        put(message, PRESS)
        self.requests.clear()
        self.archive.call(DECK_HANDLERS[0], CONTROLLER, message, entries, REPLY)
        entry = pair(*get(self.incoming + 0x0C, 2))
        expected_entry = press_entry(report, bpm, anchor)
        assert entry == expected_entry, (report, entry, expected_entry)
        return first, warm[-1], entry

    def measure_at_start(self, report, block, rate, bpm=120, anchor=0):
        first, plateau, entry = self.start_press(report, block, bpm, anchor)
        self.held = True
        self.platter_rate = rate
        rows = []
        for n in range(8):
            self.reads = []
            before = pair(*get(self.incoming + 0x0C, 2))
            old, mixed, _ = self.render(first + n * block, block)
            after = pair(*get(self.incoming + 0x0C, 2))
            scratch_audio = [frame for frame, (a, b) in enumerate(zip(mixed, old)) if a != b]
            span = int(abs(rate) * block + 0.5) + 4
            if not rate or before < 0 or (rate < 0 and before < span):
                step = 0 if rate == 0 else span if rate > 0 else -span
                assert after == before + step and not scratch_audio and not self.reads
            rows.append(dict(before=before, after=after, first_read=self.reads[0] if self.reads else None,
                             first_audible=scratch_audio[0] if scratch_audio else None, mixed=mixed))
        return dict(report=report, block=block, rate=rate, entry=entry, plateau=plateau, rows=rows)


def compare_native(cases, path, tolerance):
    lookup = {(case["report"], case["block"], case["rate"]): case for case in cases}
    results = {}
    with path.open() as capture:
        for line in DictReader(capture):
            report, block, rate = int(line["position"]), int(line["block"]), float(line["rate"])
            media, callback, frame = bool(int(line["streamed"])), int(line["callback"]), int(line["frame"])
            cursor, gain = float(line["cursor"]), float(line["gain"])
            case = lookup[(report, block, rate)]
            row = case["rows"][callback]
            expected = row["mixed"][frame] / case["plateau"]
            key = report, block, rate, media
            result = results.setdefault(key, dict(report=report, block=block, rate=rate, streamed=media,
                                               samples=0, audio_error=0.0, cursor_error=0.0))
            result["samples"] += 1
            result["audio_error"] = max(result["audio_error"], abs(gain - expected))
            result["cursor_error"] = max(result["cursor_error"], abs(cursor - max(0, row["after"])))
    if tolerance is not None:
        for result in results.values():
            assert result["audio_error"] <= tolerance and result["cursor_error"] < 1, result
    return list(results.values())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--host-capture", type=Path)
    parser.add_argument("--sample-tolerance", type=float)
    args = parser.parse_args()
    archive = ArchiveStretch(b"")
    probe = FileStartPress(archive)
    try:
        cases = [probe.measure_at_start(report, block, rate) for report, block, rate in
                 product((0, 1, 10, 100, 254, 255, 256), (64, 96, 128), (-0.5, 0, 0.5, 1.5))]
        output = dict(archive=cases)
        if args.host_capture:
            output["native"] = compare_native(cases, args.host_capture, args.sample_tolerance)
        print(json.dumps(output, indent=2))
    finally:
        probe.close()
        archive.accelerate.close()


if __name__ == "__main__":
    main()
