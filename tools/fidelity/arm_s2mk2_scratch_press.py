"""Replay platter-down from a playing TDJ1 voice and inspect both entry ramps."""

import argparse
from csv import DictReader
from itertools import product
import json
from math import trunc
from pathlib import Path

from unicorn import UC_HOOK_CODE

from arm_hotcue_controller_clock import ControllerClock
from arm_hotcue_launch import arm, beat, deck, entries, get, message, pair, put, regs, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_s2mk2_mixer_release import MixerRelease, WRITE_CLOCK_INPUT
from arm_s2mk2_release_gain import GAIN, GAIN_RETURN, samples
from arm_s2mk2_release_voice import DECK_HANDLERS, ReleaseTiming
from arm_scratch_release_cache import CLOCK, CONTROLLER, REPLY, TAG, words
from compare_key_lock import ArchiveStretch, float_word, word_float


PRESS = 0xB0
RATE = 44_100
SOURCE_LENGTH = 300_000
GAIN_SCALE = 32768
FADE_FRAMES = 256


def press_entry(report, bpm=120, anchor=0):
    origin = round(anchor * 10_000_000 / RATE)
    time = trunc(report * 10_000_000 / RATE + 0.5)
    time_per_tick = 600_000_000 / (bpm * 4096)
    tick = trunc((time - origin) / time_per_tick + 0.5)
    cue = origin + trunc(tick * time_per_tick)
    return trunc(cue * RATE / 10_000_000 + 0.5) - 255


class PlayingPress(MixerRelease):
    def __init__(self, archive):
        super().__init__(archive)
        self.hooks += [arm.hook_add(UC_HOOK_CODE, self.gain, begin=address, end=address)
                       for address in (GAIN, GAIN_RETURN)]

    def bridge(self, cpu, address, size, data):
        if address not in (0x176C00, 0x176368, 0x33164A):
            super().bridge(cpu, address, size, data)

    def prepare(self, _playing, key_lock, timing):
        if self.archive.cursor > self.base:
            arm.mem_write(self.base, bytes(self.archive.cursor - self.base))
            self.archive.cursor = self.base
        self.install(timing.rate, key_lock)
        outgoing, incoming = self.renderer, self.archive.allocate(0x500)
        for renderer in (outgoing, incoming):
            self.archive.call(0x194030, renderer, 2)
            put(renderer + 0x134, 1 << 24)
            put(renderer + 0x160, 1 << 24)
        engine = get(voice + 0x1C8)[0]
        put(engine, CLOCK)
        put(engine + 0x1C, incoming)
        put(engine + 0x6C34, 17)
        arm.mem_write(voice + 0x100, bytes(2))
        put(voice + 0x50, *words(round(SOURCE_LENGTH * 10_000_000 / RATE)))
        put(voice + 0xC4, float_word(120))
        put(CLOCK, RATE, 0, 4 * beat, 0, float_word(120))
        self.archive.call(0x1791E0, voice, CLOCK, 4 * beat, 0, stack_args=(2 * beat, 0, 0))
        controller_clock = self.archive.allocate(0x90)
        put(CONTROLLER + 4, controller_clock)
        put(controller_clock + 0x34, engine)
        put(entries, CLOCK, 4 * beat, 0)
        return outgoing, incoming

    def mixer_bridge(self, cpu, address, size, data):
        super().mixer_bridge(cpu, address, size, data)
        if address == WRITE_CLOCK_INPUT:
            put(self.route + 0x94, float_word(self.platter_rate), int(self.held), 0, 0x3FCE3175)

    def gain(self, cpu, address, _size, _data):
        if not self.held or self.renderer not in (self.outgoing, self.incoming):
            return
        if address == GAIN:
            state, pcm, _, count = (cpu.reg_read(reg) for reg in regs)
            mode, packed, delay = get(state, 3)
            name = "playback" if self.renderer == self.outgoing else "scratch"
            initial = packed >> 16
            self.gain_updates.append(dict(voice=name, mode=mode, gain=initial, count=count, delay=delay))
            if mode not in (1, 3):
                return
            before = samples(pcm, count)
            target = packed & 0xFF80
            if mode == 1:
                expected = tuple(value * min(target, initial + 128 * n) // GAIN_SCALE
                                 for n, value in enumerate(before))
            else:
                expected = tuple(value if n < delay else
                                 value * max(0, initial - 128 * (n - delay)) // GAIN_SCALE
                                 for n, value in enumerate(before))
            self.pending_gain = pcm, count, expected
        elif self.pending_gain is not None:
            pcm, count, expected = self.pending_gain
            assert samples(pcm, count) == expected
            self.pending_gain = None
            self.gain_samples += count

    def warm_cache(self, index, frame, rate):
        cache = self.caches[index]
        records = (cache + 0x25000 + n * 0x30 for n in range(get(cache + 0x30B94)[0]))
        have = {get(record + 0x10)[0] for record in records if get(record + 0x28)[0] == float_word(rate)}
        chunk = frame // CHUNK_FRAMES
        for n in range(max(0, chunk - 2), chunk + 5):
            if n not in have:
                self.cache_block(index, n, rate, TAG // 2)

    def measure_press(self, block, rate, key_lock, motion_callback):
        self.held, self.gain_updates = False, []
        self.pending_gain, self.gain_samples = None, 0
        self.prepare_mixer(ReleaseTiming(rate=rate), key_lock, SOURCE_LENGTH, 0)
        self.warm_cache(int(key_lock), pair(*get(self.outgoing + 0x0C, 2)), rate if key_lock else 1)
        arm.mem_write(deck + 0xBC, b"\1")
        for offset in range(0, 1024, block):
            _, warm, _ = self.render(RATE + offset, block)
        assert min(warm) > TAG * 0.48
        plateau = warm[-1]
        first = RATE + ((1023 // block) + 1) * block
        put(CLOCK + 0x24, *words(first))
        put(get(CONTROLLER + 4)[0] + 0x24, *words(first))
        put(entries, CLOCK, 4 * beat + round((first - RATE) * beat / (RATE / 2)), 0)
        report = pair(*get(self.mixer + 0x1C20, 2))
        raw_cursor = pair(*get(self.outgoing + 0x0C, 2))
        assert abs(report - raw_cursor * (rate if key_lock else 1)) <= 1, (block, rate, key_lock, report, raw_cursor)
        put(message, PRESS)
        self.requests.clear()
        self.archive.call(DECK_HANDLERS[0], CONTROLLER, message, entries, REPLY)
        entry = pair(*get(self.incoming + 0x0C, 2))
        assert entry == press_entry(report), (report, entry, press_entry(report))
        assert get(self.outgoing + 0x1C0)[0] == 17 and get(self.incoming + 0x1C0)[0] == 18
        assert bytes(arm.mem_read(self.outgoing + 0x1F4, 1)) == b"\0"
        assert bytes(arm.mem_read(self.incoming + 0x1F4, 1)) == b"\1"
        assert self.requests == [(7, entry, float_word(1), 3), (7, entry + 255, float_word(1), 5)]
        self.warm_cache(0, entry, 1)
        self.held = True
        playback, scratch = [], []
        for n in range(max(6, 512 // block)):
            self.platter_rate = 0.5 if motion_callback is not None and n >= motion_callback else 0
            old, mixed, _ = self.render(first + n * block, block)
            playback.extend(old)
            scratch.extend(a - b for a, b in zip(mixed, old))
        assert self.gain_samples >= 2 * FADE_FRAMES
        assert len(playback) >= FADE_FRAMES
        for frame, value in enumerate(playback):
            expected = max(0, FADE_FRAMES - frame - 1) / FADE_FRAMES
            assert abs(value / plateau - expected) < 0.00006
        assert scratch[0] == 0
        if motion_callback is None:
            assert not any(scratch)
        else:
            assert not any(scratch[:motion_callback * block])
            assert any(scratch[(motion_callback + 1) * block:])
        assert any(row["voice"] == "playback" and row["mode"] == 3 and row["gain"] == 32640
                   for row in self.gain_updates)
        assert any(row["voice"] == "scratch" and row["mode"] == 1 and row["gain"] == 0
                   for row in self.gain_updates)
        return dict(block=block, rate=rate, key_lock=key_lock, motion_callback=motion_callback,
                    report=report, read_entry=entry, warmed_sample=plateau, gain=self.gain_updates,
                    gain_samples=self.gain_samples,
                    playback=playback, scratch=scratch)


def hardware_press(archive):
    bridge = ControllerClock(archive)
    results = []
    try:
        for side in (0, 1):
            bridge.reset()
            bridge.contact(side, True)
            assert get(bridge.queue)[0] == PRESS
            words_read = bridge.capture(128)
            assert words_read[side][:3] == (0, 1, 0)
            assert words_read[1 - side][:3] == (0, 0, 0)
            results.append(dict(side=side, message=PRESS, read_rate=word_float(words_read[side][0])))
        return results
    finally:
        bridge.close()


def compare_native(cases, path, tolerance):
    lookup = {(case["block"], case["rate"], case["key_lock"], case["motion_callback"]): case for case in cases}
    summaries = {}
    with path.open() as stream:
        for row in DictReader(stream):
            block = int(row["block"])
            key_lock = bool(int(row.get("key_lock", 0)))
            rate = float(row.get("rate", 1))
            streamed = bool(int(row.get("streamed", 0)))
            motion = int(row.get("motion_callback", -1))
            motion = None if motion < 0 else motion
            archived = lookup[(block, rate, key_lock, motion)]
            frame = int(row["frame"])
            if frame >= len(archived["playback"]):
                continue
            master = float(row["gain"])
            expected = (archived["playback"][frame] + archived["scratch"][frame]) / archived["warmed_sample"]
            key = block, rate, key_lock, streamed, motion
            report = float(row.get("source_report", archived["report"]))
            preroll = float(row["preroll"])
            summary = summaries.setdefault(key, dict(block=block, rate=rate, key_lock=key_lock,
                streamed=streamed, motion_callback=motion, frames=0,
                archive_preroll=archived["report"] - archived["read_entry"], native_preroll=preroll,
                source_report=report, expected_preroll=report - press_entry(report),
                max_error=0.0, archived_last_nonzero=0, native_last_nonzero=0))
            summary["frames"] += 1
            summary["max_error"] = max(summary["max_error"], abs(master - expected))
            if expected:
                summary["archived_last_nonzero"] = frame + 1
            if master:
                summary["native_last_nonzero"] = frame + 1
    if tolerance is not None:
        for result in summaries.values():
            assert result["max_error"] <= tolerance, result
            assert abs(result["expected_preroll"] - result["native_preroll"]) <= 0.00001, result
    return list(summaries.values())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--host-capture", type=Path)
    parser.add_argument("--sample-tolerance", type=float)
    args = parser.parse_args()
    archive = ArchiveStretch(b"")
    replay = PlayingPress(archive)
    try:
        cases = [replay.measure_press(block, rate, lock, moving) for block, rate, lock, moving in
                 product((64, 96, 128, 512), (0.8, 1, 1.25), (False, True), (None, 0, 1))]
        result = dict(cases=cases)
        if args.host_capture:
            result["native"] = compare_native(cases, args.host_capture, args.sample_tolerance)
        result["hardware_commands"] = hardware_press(archive)
        print(json.dumps(result, indent=2))
    finally:
        replay.close()
        archive.accelerate.close()


if __name__ == "__main__":
    main()
