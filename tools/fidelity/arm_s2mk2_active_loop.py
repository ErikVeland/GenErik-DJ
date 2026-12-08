"""Trace platter contact and release on an active loop in the archived mixer."""

import argparse
from csv import DictReader
from itertools import chain, product
import json
from math import floor
from pathlib import Path
from struct import pack, unpack
import subprocess

from arm_hotcue_launch import arm, beat, deck, entries, get, message, pair, put, regs, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_s2mk2_mixer_release import CACHE_READ
from arm_s2mk2_release_file_start import CONTACT_END, FileStartRelease
from arm_s2mk2_release_voice import DECK_HANDLERS, ReleaseTiming
from arm_s2mk2_scratch_press import PRESS, RATE, SOURCE_LENGTH, press_entry
from arm_scratch_release_cache import CLOCK, CONTROLLER, REPLY, words
from compare_key_lock import ArchiveStretch, float_word, word_float


LOOP_START, LOOP_END = 44100, 66150


def signed_remainder(low, high, divisor_low, divisor_high):
    value, divisor = pair(low, high), pair(divisor_low, divisor_high)
    result = abs(value) % abs(divisor)
    return words(-result if value < 0 else result)


class LoopedScratch(FileStartRelease):
    constant_pcm = False

    def cache_block(self, index, chunk, speed, tag):
        super().cache_block(index, chunk, speed, tag)
        cache = self.caches[index]
        slot = get(cache + 0x30B94)[0] - 1
        record = cache + 0x25000 + slot * 0x30
        address, length = get(record + 8)[0], get(record + 0x1C)[0]
        if self.constant_pcm:
            pcm = pack("<i", 61728) * length
        else:
            frames = (44000 + int(frame * speed) // 4 for frame in range(chunk * CHUNK_FRAMES, chunk * CHUNK_FRAMES + length))
            pcm = pack(f"<{length}i", *frames)
        arm.mem_write(address, pcm)

    def mixer_bridge(self, cpu, address, size, data):
        super().mixer_bridge(cpu, address, size, data)
        if address == CACHE_READ and self.renderer in self.voice_names:
            frame = pair(cpu.reg_read(regs[1]), cpu.reg_read(regs[2]))
            self.cache_reads.append([self.voice_names[self.renderer], frame])

    def capture(self, start, block, callbacks):
        result = []
        for i in range(callbacks):
            self.cache_reads = []
            _, mixed, _ = self.render(start + i * block, block)
            result.append(dict(cursors={name: pair(*get(addr + 0xC, 2)) for addr, name in self.voice_names.items()},
                               report=pair(*get(self.mixer + 0x1C20, 2)),
                               scratch_fraction=word_float(get(self.incoming + 0x3C)[0]),
                               mixed=mixed, reads=self.cache_reads))
            if self.stereo_pcm:
                result[-1]["mixed_right"] = self.mixed_right
        return result

    def set_loop_clock(self, frame, master, report=None):
        put(CLOCK + 0x24, *words(frame))
        put(get(CONTROLLER + 4)[0] + 0x24, *words(frame))
        clock_origin, beat_origin = get(CLOCK, 2), get(CLOCK + 8, 2)
        tick = pair(*beat_origin) + round((frame - pair(*clock_origin)) * beat * master / (RATE * 60))
        put(entries, CLOCK, *words(tick))
        if report is not None:
            put(self.mixer + 0x1C20, *words(report))
            put(self.mixer + 0x3C20, *words(frame))

    def change_tempo(self, lane, value, frame, master, speed, bpm, synced):
        if lane == "master":
            new_clock = self.archive.allocate(20)
            # Use the clock rebase from the archive's master tempo handler.
            self.archive.call(0x173838, new_clock, CLOCK, float_word(value), *words(frame))
            put(CLOCK, *get(new_clock, 5))
            master = value
            new_speed = master / bpm if synced else speed
        else:
            new_speed = value
        if new_speed != speed:
            arg = self.archive.allocate(4)
            put(arg, float_word(new_speed))
            put(deck + 0x190, float_word(new_speed))
            self.archive.call(0x17FE18, deck, arg, CLOCK)
            assert get(voice + 0x124)[0] == float_word(new_speed)
        return master, new_speed

    def measure_loop(self, report, block, rate, synced, flux, hold_callbacks=8, speed=1, keylock=False, edit=None,
                     fast=False, return_callbacks=8):
        self.held = False
        self.voice_names, self.cache_reads = {}, []
        self.prepare_mixer(ReleaseTiming(rate=speed), keylock, SOURCE_LENGTH, 0)
        master = 120 * speed if synced else 120
        press_speed = speed
        put(CLOCK + 0x10, float_word(master))
        put(deck + 0x190, float_word(speed))
        put(voice + 0x124, float_word(speed))
        cache_rate = word_float(float_word(speed)) if keylock else 1
        cache_start, cache_end = (int(float32(frame / cache_rate)) for frame in (LOOP_START, LOOP_END))
        self.warm_cache(0, LOOP_START, 1)
        self.warm_cache(0, LOOP_END, 1)
        if fast:
            for frame in range(LOOP_START, LOOP_END, 4 * CHUNK_FRAMES):
                self.warm_cache(0, frame, 1)
        if keylock:
            self.warm_cache(1, cache_start, cache_rate)
            self.warm_cache(1, cache_end, cache_rate)
        arm.mem_write(deck + 0xBC, b"\1")
        for index in range(0, 1024, block):
            self.render(RATE + index, block)
        arm.mem_write(deck + 0x14, bytes((synced, 1, flux)))
        arm.mem_write(voice + 0x144, b"\1")
        put(deck + 0x1C, *words(2 * beat), *words(3 * beat))
        put(voice + 0x1B4, *words(2 * beat), *words(3 * beat))
        self.archive.call(0x194A96, self.outgoing, *words(cache_start), cache_end, stack_args=(0,))
        first = RATE + ((1023 // block) + 1) * block
        self.set_loop_clock(first, master)
        put(self.outgoing + 0xC, *words(int(float32(report / cache_rate))))
        put(self.mixer + 0x1C20, *words(report))
        put(self.mixer + 0x3C20, *words(first))
        put(message, PRESS)
        self.requests.clear()
        self.archive.call(DECK_HANDLERS[0], CONTROLLER, message, entries, REPLY)
        self.voice_names = {self.outgoing: "playback", self.incoming: "scratch", self.resumed: "resume"}
        entry = pair(*get(self.incoming + 0xC, 2))
        assert entry == press_entry(report)
        assert [request[1] for request in self.requests] == [entry, LOOP_START, entry + 255]
        self.held, self.platter_rate = True, rate
        if edit:
            lane, callback, target = edit
            held = self.capture(first, block, callback)
            change = first + callback * block
            self.set_loop_clock(change, master)
            master, speed = self.change_tempo(lane, target, change, master, speed, 120, synced)
            held += self.capture(change, block, hold_callbacks - callback - (4 if fast else 0))
            if fast:
                self.platter_rate = -0.5 if rate < 0 else 0.5
                held += self.capture(first + (hold_callbacks - 4) * block, block, 4)
        else:
            held = self.capture(first, block, hold_callbacks)
        lift = first + hold_callbacks * block
        self.set_loop_clock(lift, master)
        self.requests.clear()
        put(message, CONTACT_END)
        self.archive.call(DECK_HANDLERS[0], CONTROLLER, message, entries, REPLY)
        assert not self.requests
        self.dispatch(DECK_HANDLERS[0], 1)
        resume = pair(*get(self.resumed + 0xC, 2))
        assert get(self.resumed + 0x1C0)[0] == 19
        if edit and keylock:
            cache_rate = word_float(float_word(speed))
            cache_start, cache_end = (int(float32(frame / cache_rate)) for frame in (LOOP_START, LOOP_END))
            for frame in range(cache_start, cache_end, 4 * CHUNK_FRAMES):
                self.warm_cache(1, frame, cache_rate)
            self.warm_cache(1, cache_end, cache_rate)
        assert pair(*get(self.resumed + 0x1C, 2)) == cache_start
        assert pair(*get(self.resumed + 0x24, 2)) == cache_end
        assert arm.mem_read(deck + 0x15, 1) == b"\1"
        if not synced and not flux:
            projected = self.requests[0][1]
            expected = press_entry(projected)
            if not LOOP_START <= expected + 255 < LOOP_END:
                expected = LOOP_START - 255
            assert resume == expected, (report, block, rate, projected, resume, expected)
        self.held = False
        after = self.capture(lift, block, return_callbacks)
        return dict(report=report, block=block, rate=rate, synced=synced, flux=flux, entry=entry, held=held,
                    first=first, lift=lift, speed=speed, keylock=keylock, constant_pcm=self.constant_pcm,
                    press_speed=press_speed, edit=edit, fast=fast,
                    resume=resume, deadline=pair(*get(self.resumed + 0x190, 2)) - lift,
                    requests=list(self.requests), after=after)


def float32(value):
    return unpack("<f", pack("<f", value))[0]


def flux_loop_release(report, first, lift, synced):
    """Predict the archived release for this fixture's fixed 120 BPM clocks."""
    def master_tick(frame):
        return 4 * beat + round((frame - RATE) * beat / (RATE / 2))

    def master_frame(tick):
        return RATE + int((tick - 4 * beat) / beat * 60 / 120 * RATE)

    start = master_frame(master_tick(first))
    master = master_tick(lift)
    resume_time = master_frame(master)
    elapsed = float32(float32(resume_time - start) * 120)
    elapsed_ticks = int(float32(elapsed / float32(RATE / beat)) / 60)
    continuing = round(report / (RATE / 2) * beat) + elapsed_ticks
    if synced:
        half = beat // 2
        lower = continuing // half * half + master % half
        closest = min((lower, lower + (half if lower < continuing else -half)),
                      key=lambda tick: (abs(tick - continuing), -tick))
        if float32(abs(closest - continuing) / beat) < 0.0125:
            continuing = closest
    wrapped = continuing
    if continuing > 3 * beat:
        remainder = (continuing - 3 * beat) % beat
        wrapped = 2 * beat + remainder if remainder else 3 * beat
    elif continuing < 2 * beat:
        wrapped = 2 * beat + (continuing - 2 * beat) % beat
    source_time = int(wrapped / beat * 60 / 120 * 10_000_000)
    cue = floor(source_time / (10_000_000 / RATE) + 0.5)
    return cue - 255, resume_time - lift - 255


def compare_native(case, binary, streamed, release=False):
    args = (case["report"], case["block"], case["rate"], int(streamed))
    hold_callbacks = len(case["held"])
    mode = "--scratch-press-loop"
    if case["flux"]:
        mode = "--scratch-release-flux-loop"
        args += (hold_callbacks, int(case["synced"]))
    elif release:
        mode = "--scratch-release-loop"
        args += (case["deadline"], int(case["synced"]))
    output = subprocess.check_output([str(binary), mode, *map(str, args)], text=True)
    rows = list(DictReader(output.splitlines()))
    assert len(rows) == (hold_callbacks + (8 if release else 0)) * case["block"]
    stats = dict(streamed=streamed, frames=len(rows), audio_error=0, cursor_error=0, report_error=0)
    release_error = seam_error = 0
    wrap = max(0, case["deadline"]) + LOOP_END - case["resume"]
    for row in rows:
        index = int(row["callback"])
        callback = case["held"][index] if index < hold_callbacks else case["after"][index - hold_callbacks]
        frame = int(row["frame"])
        audio_error = abs(float(row["gain"]) - callback["mixed"][frame] / 61726)
        if index < hold_callbacks:
            stats["audio_error"] = max(stats["audio_error"], audio_error)
            stats["cursor_error"] = max(stats["cursor_error"], abs(float(row["cursor"]) - callback["cursors"]["scratch"]))
            stats["report_error"] = max(stats["report_error"], abs(float(row["report"]) - callback["report"]))
        else:
            assert float(row["entry"]) == case["resume"], (args, row, case["resume"])
            if case["flux"]:
                assert int(row["deadline"]) == case["deadline"], (args, row, case["deadline"])
            offset = (index - hold_callbacks) * case["block"] + frame
            # GenErik retains its short smoothing after the normal playback voice wraps.
            if wrap - 1 <= offset <= wrap + 88:
                seam_error = max(seam_error, audio_error)
            else:
                release_error = max(release_error, audio_error)
    # The extended hold exposes a fractional native cursor. The integer report still matches the archive.
    cursor_tolerance = 1.0001 if case["flux"] and hold_callbacks > 8 else 0
    assert stats["audio_error"] < 0.00004 and stats["cursor_error"] <= cursor_tolerance, (args, stats)
    assert stats["report_error"] == 0, (args, stats)
    if release:
        assert release_error < 0.00025, (args, release_error)
        stats.update(release_audio_error=release_error, seam_audio_error=seam_error)
    return stats


def compare_speed_audio(case, binary, streamed):
    width = case["block"]
    hold = len(case["held"])
    speed = case["speed"]
    keylock = case["keylock"]
    edit = case["edit"]
    args = (case["report"], width, case["rate"], int(streamed), hold, int(case["synced"]),
            case["press_speed"], int(keylock), int(case["constant_pcm"]))
    mode = "--scratch-release-flux-loop"
    if edit:
        args += edit
        mode = "--scratch-release-fast-scratch" if case["fast"] else "--scratch-release-moving-tempo"
    output = subprocess.check_output([str(binary), mode, *map(str, args)], text=True)
    rows = list(DictReader(output.splitlines()))
    assert len(rows) == (hold + 8) * width
    anchor = case["resume"] * (speed if keylock else 1)
    press_wrap = (LOOP_END - case["report"]) / case["press_speed"]
    release_wrap = (LOOP_END - anchor) / speed
    metrics = dict(streamed=streamed, frames=len(rows), press_audio_error=0, release_audio_error=0,
                   press_seam_error=0, release_seam_error=0, release_gain_at_256=0)
    archive_audio = [sample / 61726 for callback in case["held"] + case["after"] for sample in callback["mixed"]]
    native_audio = [float(row["gain"]) for row in rows]
    for i, (native, archived) in enumerate(zip(native_audio, archive_audio)):
        callback = i // width
        error = abs(native - archived)
        if callback < hold:
            if abs(i - press_wrap) <= 3:
                name = "press_seam_error"
            else:
                name = "press_audio_error"
        else:
            row = rows[i]
            assert abs(float(row["entry"]) - anchor) < 1e-7 and int(row["deadline"]) == case["deadline"], (args, row)
            offset = i - hold * width
            # Retain the residual from the existing playback seam smoothing.
            if release_wrap - 3 <= offset <= release_wrap + 88:
                name = "release_seam_error"
            else:
                name = "release_audio_error"
        metrics[name] = max(metrics[name], error)
    if edit:
        archived_reports = [part["report"] for part in case["held"]]
        native_reports = [int(rows[index * width]["report"]) for index in range(hold)]
        assert native_reports == archived_reports, (args, native_reports, archived_reports)
        metrics["held_reports"] = native_reports
        if case["fast"]:
            archived_heads = [part["cursors"]["scratch"] + part["scratch_fraction"] for part in case["held"]]
            native_heads = [float(rows[index * width]["cursor"]) for index in range(hold)]
            cursor_error = max(abs(native - archived) for native, archived in zip(native_heads, archived_heads))
            metrics["held_cursor_error"] = cursor_error
            assert cursor_error <= 0.0001, (args, native_heads, archived_heads)
    if not keylock:
        assert max(metrics["press_audio_error"], metrics["press_seam_error"]) < 0.00005, (args, metrics)
        assert metrics["release_audio_error"] < 0.00025, (args, metrics)
    metrics["release_gain_at_256"] = native_audio[hold * width + 256]
    if case["rate"] == 0 and hold * width > 256:
        original_onset = next(i for i, sample in enumerate(archive_audio[hold * width:]) if sample)
        native_onset = next(i for i, sample in enumerate(native_audio[hold * width:]) if sample)
        metrics["stationary_onset"] = [original_onset, native_onset]
        assert original_onset == native_onset == 1, (args, metrics)
    return metrics

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--native", type=Path)
    parser.add_argument("--release", action="store_true")
    parser.add_argument("--flux-clock", action="store_true")
    parser.add_argument("--speed-audio", action="store_true")
    parser.add_argument("--moving-tempo", action="store_true")
    parser.add_argument("--fast-scratch", action="store_true")
    args = parser.parse_args()
    if args.speed_audio and (args.native is None or args.flux_clock or args.release):
        parser.error("--speed-audio requires --native and runs its own clock and mixer checks.")
    if (args.moving_tempo or args.fast_scratch) and (
        args.native is None or args.speed_audio or args.flux_clock or args.release or args.moving_tempo and args.fast_scratch
    ):
        parser.error("Select one tempo comparison and pass --native.")
    archive = ArchiveStretch(b"")
    archive.imports[0x5D05CC] = signed_remainder
    probe = LoopedScratch(archive)
    try:
        cases = []
        matrix = product((44100, 44164, 44340, 44356, 44370, 66086, 66145), (64, 96, 128), (-0.5, 0, 0.5),
                         (False, True), (False, True))
        if args.flux_clock:
            loop_edges = product((44100, 44164, 44340, 44356, 44370, 64960, 66086, 66145), (64, 96, 128),
                                 (-0.5, 0, 0.5), (False, True), (True,), (1, 8, 19, 32))
            sync_threshold = product((44844, 44849, 45124, 45398, 45404), (64, 96, 128), (0,),
                                     (False, True), (True,), (8,))
            matrix = chain(loop_edges, sync_threshold)
        if args.moving_tempo or args.fast_scratch:
            reports = (53000, 66086) if args.fast_scratch else (44370, 66086)
            rates = (-8, -4.25, -3.5, 3.5, 4.25, 8) if args.fast_scratch else (-0.5, 0.5)
            changes = (0.75, 1.25) if args.fast_scratch else (0.8, 1.25)
            regular = product(reports, (64, 96, 128), rates, ("local", "master"), changes, (True,))
            patterned = ((report, 128, rate, "local", 0.75, False) for report, rate in
                         ((53000, -8), (66086, 8), (53000, 8), (44164, -8))) if args.fast_scratch else ()
            for report, width, rate, lane, change, constant in chain(regular, patterned):
                probe.constant_pcm = constant
                synced = lane == "master"
                value = 120 * change if synced else change
                hold = 12 if args.fast_scratch else 8
                case = probe.measure_loop(report, width, rate, synced, True, hold, 1, False, (lane, 4, value),
                                          fast=args.fast_scratch)
                case["native"] = [compare_speed_audio(case, args.native, stream) for stream in (False, True)]
                print(json.dumps({key: item for key, item in case.items() if key not in ("held", "after")}), flush=True)
            return
        if args.speed_audio:
            speeds = (0.75, 1.25)
            settings = ((False, False), (True, True), (True, False))
            regular = product((44100, 44370, 66086, 66145), (64, 96, 128), (-0.5, 0, 0.5),
                              (False, True), (True,), (8,), speeds, settings)
            during_fade = product((66086, 66145), (64, 96, 128), (-0.5, 0, 0.5), (False, True),
                                  (True,), (1,), speeds, settings)
            for *inputs, (lock, constant) in chain(regular, during_fade):
                probe.constant_pcm = constant
                case = probe.measure_loop(*inputs, lock)
                case["native"] = [compare_speed_audio(case, args.native, stream) for stream in (False, True)]
                case = {key: value for key, value in case.items() if key not in ("held", "after")}
                print(json.dumps(case), flush=True)
            return
        for inputs in matrix:
            case = probe.measure_loop(*inputs)
            if args.flux_clock:
                expected = flux_loop_release(case["report"], case["first"], case["lift"], case["synced"])
                observed = case["resume"], case["deadline"]
                assert expected == observed, (inputs, expected, observed)
                if args.native:
                    case["native"] = [compare_native(case, args.native, streamed, True) for streamed in (False, True)]
                case = {key: value for key, value in case.items() if key not in ("held", "after")}
            elif args.native and not case["flux"] and (args.release or not case["synced"]):
                case["native"] = [compare_native(case, args.native, streamed, args.release) for streamed in (False, True)]
            cases.append(case)
        print(json.dumps(dict(cases=cases), indent=2))
    finally:
        probe.close()
        archive.accelerate.close()


if __name__ == "__main__":
    main()
