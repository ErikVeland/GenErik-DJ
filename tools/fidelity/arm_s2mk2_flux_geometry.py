"""Compare the S2 MK2 Flux loop entry across source and master clocks."""

import argparse
from itertools import product
import json
from math import isclose, trunc
from pathlib import Path
import subprocess

from arm_hotcue_launch import arm, beat, deck, entries, get, message, pair, put, voice
from arm_s2mk2_active_loop import LoopedScratch, signed_remainder
from arm_s2mk2_release_file_start import CONTACT_END
from arm_s2mk2_release_voice import DECK_HANDLERS, ReleaseTiming
from arm_s2mk2_scratch_press import PRESS, RATE, SOURCE_LENGTH, press_entry
from arm_scratch_release_cache import CLOCK, CONTROLLER, REPLY, words
from compare_key_lock import ArchiveStretch, float_word, word_float


class FluxGeometry(LoopedScratch):
    def set_geometry_clock(self, frame, report, master):
        put(CLOCK + 0x24, *words(frame))
        put(get(CONTROLLER + 4)[0] + 0x24, *words(frame))
        tick = 4 * beat + round((frame - RATE) * beat * master / (RATE * 60))
        put(entries, CLOCK, *words(tick))
        put(self.mixer + 0x1C20, *words(report))
        put(self.mixer + 0x3C20, *words(frame))

    def measure_geometry(self, bpm, master, anchor, length, hold, offset, synced, keylock, free_rate):
        speed = master / bpm if synced else free_rate
        origin = round(anchor * 10_000_000 / RATE)
        first_tick, last_tick = 2 * beat, 2 * beat + length

        def source(tick):
            time = origin + trunc(tick * 600_000_000 / (bpm * beat))
            return trunc(time * RATE / 10_000_000 + 0.5)

        start, end = source(first_tick), source(last_tick)
        report = start if offset is None else end + offset
        self.held = False
        self.voice_names, self.cache_reads = {}, []
        self.prepare_mixer(ReleaseTiming(rate=speed), keylock, SOURCE_LENGTH, 0)
        put(voice + 0xC4, float_word(bpm))
        put(voice + 0x160, *words(origin))
        put(CLOCK + 0x10, float_word(master))
        put(deck + 0x190, float_word(speed))
        put(voice + 0x124, float_word(speed))
        arm.mem_write(deck + 0xBC, b"\1")
        arm.mem_write(deck + 0x14, bytes((synced, 1, 1)))
        arm.mem_write(voice + 0x144, b"\1")
        bounds = (*words(first_tick), *words(last_tick))
        put(deck + 0x1C, *bounds)
        put(voice + 0x1B4, *bounds)
        put(self.outgoing + 0xC, *words(report))

        first = 1029
        self.set_geometry_clock(RATE + first, report, master)
        put(message, PRESS)
        self.requests.clear()
        self.archive.call(DECK_HANDLERS[0], CONTROLLER, message, entries, REPLY)
        press = pair(*get(self.incoming + 0xC, 2))
        assert press == press_entry(report, bpm, anchor)

        lift = first + hold
        self.set_geometry_clock(RATE + lift, report, master)
        put(message, CONTACT_END)
        self.archive.call(DECK_HANDLERS[0], CONTROLLER, message, entries, REPLY)
        self.dispatch(DECK_HANDLERS[0], 1)
        entry = pair(*get(self.resumed + 0xC, 2))
        deadline = pair(*get(self.resumed + 0x190, 2)) - RATE
        assert get(self.resumed + 0x1C0)[0] == 19 and arm.mem_read(deck + 0x15, 1) == b"\1"
        assert pair(*get(self.incoming + 0x198, 2)) == deadline + RATE
        return dict(bpm=bpm, master=master, anchor=anchor, speed=speed, synced=synced, keylock=keylock,
                    bounds=[start, end], report=report, press=press, first=first, hold=hold,
                    cache_entry=entry, deadline=deadline)


def compare_native(case, binary, rate):
    scale = rate / RATE
    args = (rate, case["bpm"], case["master"], case["anchor"] * scale, case["speed"],
            int(case["synced"]), int(case["keylock"]), *(edge * scale for edge in case["bounds"]),
            case["report"] * scale, round(case["first"] * scale), round(case["hold"] * scale))
    observed = json.loads(subprocess.check_output([str(binary), "--scratch-flux-geometry", *map(str, args)], text=True))
    cache_scale = word_float(float_word(case["speed"])) if case["keylock"] else 1
    expected_entry = case["cache_entry"] * cache_scale * scale
    expected_delay = round(case["deadline"] * scale) - args[-2] - args[-1]
    assert isclose(observed["press"], case["press"] * scale, rel_tol=1e-11), (args, observed, case)
    assert isclose(observed["entry"], expected_entry, rel_tol=1e-11), (args, observed, expected_entry)
    assert observed["delay"] == expected_delay, (args, observed, expected_delay)
    assert isclose(observed["speed"], case["speed"], rel_tol=1e-11), (args, observed, case)
    return observed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--native", type=Path, required=True)
    args = parser.parse_args()
    archive = ArchiveStretch(b"")
    archive.imports[0x5D05CC] = signed_remainder
    replay = FluxGeometry(archive)
    try:
        for controls in product((96, 120, 137.5), (113, 120, 144.5), (-1373, 0, 6147), (beat // 4, beat),
                                (147, 735, 44_100), (None, -64, -1), (False, True), (False, True)):
            for free_rate in ((1,) if controls[-2] else (0.8, 1.25)):
                case = replay.measure_geometry(*controls, free_rate)
                case["native"] = {rate: compare_native(case, args.native, rate) for rate in (44_100, 48_000)}
                print(json.dumps(case), flush=True)
    finally:
        replay.close()
        archive.accelerate.close()


if __name__ == "__main__":
    main()
