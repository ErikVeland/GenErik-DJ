"""Compare the Flux loop mixer with archive-generated Key Lock PCM."""

import argparse
import ctypes as C
from csv import DictReader
from itertools import product
import json
from math import cos, exp, isfinite, log10, pi, sin, sqrt
from pathlib import Path
from struct import pack, unpack
import subprocess
import wave

from arm_hotcue_launch import arm, get, regs
from arm_key_lock_cache import CHUNK_FRAMES, CacheReplay, SLOTS
from arm_s2mk2_active_loop import LOOP_END, LOOP_START, LoopedScratch, signed_remainder
from arm_s2mk2_release_gain import GAIN, GAIN_RETURN, samples as mixer_samples
from arm_s2mk2_scratch_press import RATE, SOURCE_LENGTH
from compare_key_lock import ArchiveStretch, float_word
from compare_key_lock_stereo import stereo_metrics


PCM_SCALE = 16777216
PROBE_REFERENCE = 61728


def source_pcm(percussive):
    mono = []
    for frame in range(SOURCE_LENGTH):
        t = frame / RATE
        tone = 3900 * sin(2 * pi * 440 * t) + 1700 * sin(2 * pi * 997 * t)
        if percussive:
            hit = (frame - LOOP_START - 32) % (RATE // 8) / RATE
            attack = 8500 * exp(-75 * hit) * sin(2 * pi * (61 * hit + 10 * (1 - exp(-75 * hit))))
            tone = tone * (0.45 + 0.3 * sin(2 * pi * t)) + attack
        mono.append(round(tone))
    return mono


def stretched_chunks(archive, speed, end_source=75_000):
    worker = CacheReplay(archive)
    start = int(30_000 / speed) // CHUNK_FRAMES
    stop = int(end_source / speed) // CHUNK_FRAMES + 4
    buffers = {}
    try:
        for chunk in range(start, stop):
            sequence = [("stretch", 0, chunk)]
            if chunk == start:
                sequence = [("pre-roll", 0, chunk)] + sequence
            worker.read(chunk, speed, sequence)
            for slot in range(SLOTS):
                record = worker.records + slot * 0x30
                if (arm.mem_read(record, 1)[0] and get(record + 0x10)[0] == chunk
                        and get(record + 0x28)[0] == float_word(speed)):
                    length = get(record + 0x1C)[0]
                    channels = tuple(bytes(arm.mem_read(pointer, length * 4)) for pointer in get(record + 8, 2))
                    buffers[chunk] = channels
                    break
            assert chunk in buffers
    finally:
        worker.close()
    return buffers


class MusicalScratch(LoopedScratch):
    def __init__(self, archive, channels, stretched, stereo):
        super().__init__(archive)
        self.channels = channels
        self.stretched = stretched
        self.stereo_pcm = stereo

    def gain(self, cpu, address, size, data):
        super().gain(cpu, address, size, data)
        if address == GAIN and self.renderer == self.resumed:
            state, pcm, _, count = (cpu.reg_read(reg) for reg in regs)
            mode, packed, _ = get(state, 3)
            if mode == 1:
                self.pending_resume_gain = pcm, mixer_samples(pcm, count), packed >> 16, packed & 0xFF80
        elif address == GAIN_RETURN and self.pending_resume_gain is not None:
            pcm, before, initial, target = self.pending_resume_gain
            expected = tuple(value * min(target, initial + 128 * i) // 32768 for i, value in enumerate(before))
            assert mixer_samples(pcm, len(before)) == expected
            self.resume_gain_samples += len(before)
            self.pending_resume_gain = None

    def measure_loop(self, *args, **kwargs):
        self.resume_gain_samples = 0
        self.pending_resume_gain = None
        result = super().measure_loop(*args, **kwargs)
        assert self.resume_gain_samples and self.pending_resume_gain is None
        result["archive_gain_samples"] = self.resume_gain_samples
        return result

    def cache_block(self, index, chunk, speed, tag):
        super().cache_block(index, chunk, speed, tag)
        cache = self.caches[index]
        slot = get(cache + 0x30B94)[0] - 1
        record = cache + 0x25000 + slot * 0x30
        left, right = get(record + 8, 2)
        count = get(record + 0x1C)[0]
        if speed == 1:
            first = chunk * CHUNK_FRAMES
            channels = tuple(pack(f"<{count}i", *(sample * 512 for sample in samples[first:first + count]))
                             for samples in self.channels)
        else:
            channels = self.stretched[speed][chunk]
        arm.mem_write(left, channels[0])
        if self.stereo_pcm:
            assert left != right
            arm.mem_write(right, channels[1])



class NativeStretch:
    def __init__(self, library, channels):
        self.library = C.CDLL(str(library))
        self.pcm = (C.c_float * (2 * len(channels[0])))(
            *(sample / 32768 for frame in zip(*channels) for sample in frame))
        fp = C.POINTER(C.c_float)
        self.library.tdj_keylock_create.argtypes = [C.c_double]
        self.library.tdj_keylock_create.restype = C.c_void_p
        self.library.tdj_keylock_destroy.argtypes = [C.c_void_p]
        self.library.tdj_keylock_destroy.restype = None
        self.library.tdj_keylock_sample_loop.restype = None
        self.library.tdj_keylock_sample_loop.argtypes = [
            C.c_void_p, fp, C.c_uint64, C.c_double, C.c_double, C.c_double, C.c_bool,
            C.c_double, C.c_double, fp, fp,
        ]

    def render(self, start, speed, frames):
        processor = self.library.tdj_keylock_create(RATE)
        assert processor
        position = start
        left, right = C.c_float(), C.c_float()
        channels = ([], [])
        try:
            for _ in range(frames):
                self.library.tdj_keylock_sample_loop(
                    processor, self.pcm, len(self.pcm) // 2, RATE, position, speed, True,
                    LOOP_START, LOOP_END, C.byref(left), C.byref(right))
                channels[0].append(left.value)
                channels[1].append(right.value)
                position += speed
                if position >= LOOP_END:
                    position = LOOP_START + (position - LOOP_END) % (LOOP_END - LOOP_START)
        finally:
            self.library.tdj_keylock_destroy(processor)
        return channels


def rms(values):
    return sqrt(sum(sample * sample for sample in values) / len(values))


def compare(case, binary, source, streamed, independent):
    width = case["block"]
    hold = len(case["held"])
    args = (case["report"], width, case["rate"], int(streamed), hold, int(case["synced"]),
            case["press_speed"], 1, source)
    mode = "--scratch-release-flux-pcm"
    if case["edit"]:
        args += case["edit"]
        mode = "--scratch-release-flux-pcm-tempo"
    if len(case["after"]) > 8:
        args += (RATE,)
    output = subprocess.check_output([str(binary), mode, *map(str, args)], text=True)
    rows = list(DictReader(output.splitlines()))
    assert len(rows) == (hold + len(case["after"])) * width
    entry = case["resume"] * case["speed"]
    for row in rows[hold * width:]:
        assert abs(float(row["entry"]) - entry) < 1e-7 and int(row["deadline"]) == case["deadline"]
    stereo = "mixed_right" in case["after"][0]
    keys = (("gain", "mixed"), ("gain_r", "mixed_right")) if stereo else (("gain", "mixed"),)
    native = [[float(row[column]) * PROBE_REFERENCE / PCM_SCALE for row in rows] for column, _ in keys]
    archive = [[sample / PCM_SCALE for callback in case["held"] + case["after"] for sample in callback[key]]
               for _, key in keys]
    split = hold * width
    settled = ((256 + width - 1) // width) * width
    wet = independent.render(entry, case["speed"], len(case["after"]) * width) if independent else None
    results = []
    for index, (n, a) in enumerate(zip(native, archive)):
        assert all(map(isfinite, n)) and all(map(isfinite, a))
        n, a = n[split:], a[split:]
        assert rms(n[settled:]) > 0 and rms(a[settled:]) > 0
        result = dict(streamed=streamed, frames=len(n), release_archive_rms=rms(a[:256]),
                      release_native_rms=rms(n[:256]), settled_archive_rms=rms(a[settled:]),
                      settled_native_rms=rms(n[settled:]),
                      waveform_error_rms=rms([left - right for left, right in zip(n[settled:], a[settled:])]))
        if wet is not None:
            gains = [min(i, 255) / 256 if i < settled else 1 for i in range(len(n))]
            result["standalone_error"] = max(abs(actual - sample * gain)
                                             for actual, sample, gain in zip(n, wet[index], gains))
            assert result["standalone_error"] < 2e-7, (args, result)
        results.append(result)
    result = results[0]
    if stereo:
        result["right"] = results[1]
        for label, channels in (("archive", archive), ("native", native)):
            result[f"{label}_stereo"] = stereo_metrics([channel[split + settled:] for channel in channels])
            result[f"{label}_release_stereo"] = stereo_metrics([channel[split:split + 256] for channel in channels])
    if len(case["after"]) > 8:
        result["native_wraps"] = loop_wraps(
            [float(row["cursor"]) for row in rows[split::width]], width, LOOP_START, LOOP_END, case["speed"])
    return result, native, archive


def loop_wraps(cursors, block, loop_start, loop_end, speed):
    return [
        dict(callback_end=index * block, output_frame=index * block - (after - loop_start) / speed)
        for index, (before, after) in enumerate(zip(cursors, cursors[1:]), 2)
        if before - after > (loop_end - loop_start) / 2
    ]


def measure_return_windows(native, archived, ranges):
    summary = []
    for first, last in ranges:
        a = stereo_metrics([channel[first:last] for channel in archived])
        n = stereo_metrics([channel[first:last] for channel in native])
        summary.append(dict(first=first, end=last, archive=a, native=n))
    return summary


def compare_long_return(probe, args):
    final_speed = 1.25 if args.speed == 0.75 else 0.75
    for (report, width, hold), synced in product(((44370, 128, 2), (66086, 96, 8)), (False, True)):
        edit = ("master", hold // 2, 120 * final_speed) if synced else ("local", hold // 2, final_speed)
        callbacks = (RATE + width - 1) // width
        case = probe.measure_loop(report, width, 0.5, synced, True, hold, args.speed, True, edit,
                                  return_callbacks=callbacks)
        resident, native, archive = compare(case, args.native, args.source, False, None)
        streamed, streamed_pcm, _ = compare(case, args.native, args.source, True, None)
        assert native == streamed_pcm and resident["native_wraps"] == streamed["native_wraps"]
        split = hold * width
        archived = [channel[split:split + RATE] for channel in archive]
        current = [channel[split:split + RATE] for channel in native]
        for path in (archived, current):
            assert all(left or right for left, right in zip(path[0][256:], path[1][256:])), (report, width, edit)
        archive_wraps = loop_wraps([callback["cursors"]["resume"] for callback in case["after"]], width,
                                  LOOP_START / final_speed, LOOP_END / final_speed, 1)
        native_wraps = resident["native_wraps"]
        assert len(archive_wraps) == len(native_wraps) > 0
        for a, n in zip(archive_wraps, native_wraps):
            assert a["callback_end"] == n["callback_end"], (report, width, edit, a, n)
            assert abs(a["output_frame"] - n["output_frame"]) < 0.0001, (report, width, edit, a, n)
        edges = (0, 256, 1024, 4410, 11025, 22050, RATE)
        seams = [round(event["output_frame"]) for event in archive_wraps]
        print(json.dumps(dict(report=report, width=width, hold=hold, synced=synced, edit=edit,
                              press_speed=args.speed, resume_cache_frame=case["resume"], deadline=case["deadline"],
                              archive_wraps=archive_wraps, native_wraps=native_wraps,
                              windows=measure_return_windows(current, archived, zip(edges, edges[1:])),
                              seam_windows=measure_return_windows(current, archived,
                                                                 [(frame - 256, frame + 256) for frame in seams]))),
              flush=True)


def lane_dominance(channels, tones):
    result = []
    for index, samples in enumerate(channels):
        tail = samples[-256:]
        powers = []
        for tone in tones:
            omega = 2 * pi * tone / RATE
            real = sum(sample * cos(omega * frame) for frame, sample in enumerate(tail))
            imaginary = sum(sample * sin(omega * frame) for frame, sample in enumerate(tail))
            powers.append(real * real + imaginary * imaginary)
        assert powers[index] > 4 * powers[1 - index], (index, tones, powers)
        result.append(10 * log10(powers[index] / powers[1 - index]))
    return result


def compare_moving_release(probe, args, independent):
    final_speed = 1.25 if args.speed == 0.75 else 0.75
    for report, width, synced, (hold, edit_at) in product(
        (44100, 44370, 66086), (64, 96, 128), (False, True), ((2, 1), (8, 4))
    ):
        lane = "master" if synced else "local"
        target = 120 * final_speed if synced else final_speed
        edit = (lane, edit_at, target)
        returns = {}
        for rate in (-0.5, 0, 0.5):
            case = probe.measure_loop(report, width, rate, synced, True, hold, args.speed, True, edit)
            isolate = independent if rate == 0 and hold == 8 else None
            resident, native, archived = compare(case, args.native, args.source, False, isolate)
            streamed, streamed_pcm, _ = compare(case, args.native, args.source, True, None)
            assert native == streamed_pcm
            returns[rate] = case["resume"], case["deadline"], native, archived, resident, streamed
        entry, deadline, stationary_native, stationary_archive, stationary, _ = returns[0]
        if args.channel_tones:
            stationary["archive_lane_dominance_db"] = lane_dominance(stationary_archive, args.channel_tones)
            stationary["native_lane_dominance_db"] = lane_dominance(stationary_native, args.channel_tones)
        for rate in (-0.5, 0.5):
            cue, wait, native, archived, resident, streamed = returns[rate]
            assert (cue, wait) == (entry, deadline), (report, width, edit, hold, rate, returns[0][:2], (cue, wait))
            differences = [[abs((a - sa) - (n - sn)) for a, sa, n, sn in zip(ac, sac, nc, snc)]
                           for ac, sac, nc, snc in zip(archived, stationary_archive, native, stationary_native)]
            split = width * hold
            held_peak = max(max(channel[:split]) for channel in differences)
            release_peak = max(max(channel[split:]) for channel in differences)
            settled_peak = max(max(channel[split + 384:]) for channel in differences)
            held_limit = 1e-6 if probe.stereo_pcm else 2e-7
            assert held_peak < held_limit and release_peak < 1e-6 and settled_peak < 2e-7, (
                report, width, edit, hold, rate, held_peak, release_peak, settled_peak)
            print(json.dumps(dict(report=report, width=width, synced=synced, hold=hold, edit=edit,
                                  initial_speed=args.speed, final_speed=final_speed, percussive=args.percussive,
                                  motion=rate, cache_entry=entry, deadline=deadline,
                                  isolated_held_error=held_peak, isolated_release_error=release_peak,
                                  isolated_settled_error=settled_peak,
                                  resident=resident, streamed=streamed, stationary=returns[0][4])), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--native", type=Path, required=True)
    parser.add_argument("--keylock-library", type=Path, required=True)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--speed", type=float, choices=(0.75, 1.25), required=True)
    fixtures = parser.add_mutually_exclusive_group()
    fixtures.add_argument("--percussive", action="store_true")
    fixtures.add_argument("--stereo-wav", type=Path)
    parser.add_argument("--moving-tempo", action="store_true")
    parser.add_argument("--long-return", action="store_true")
    parser.add_argument("--channel-tones", nargs=2, type=float, metavar=("LEFT_HZ", "RIGHT_HZ"))
    args = parser.parse_args()
    if args.channel_tones and (not args.stereo_wav or not args.moving_tempo or args.long_return):
        parser.error("--channel-tones requires the short stereo --moving-tempo comparison.")
    if args.long_return and (not args.stereo_wav or not args.moving_tempo):
        parser.error("--long-return requires --stereo-wav and --moving-tempo.")
    if args.stereo_wav:
        with wave.open(str(args.stereo_wav), "rb") as audio:
            assert (audio.getnchannels(), audio.getsampwidth(), audio.getframerate()) == (2, 2, RATE)
            samples = audio.readframes(SOURCE_LENGTH)
        assert len(samples) == SOURCE_LENGTH * 4
        decoded = unpack(f"<{2 * SOURCE_LENGTH}h", samples)
        channels = decoded[::2], decoded[1::2]
    else:
        mono = source_pcm(args.percussive)
        channels = mono, mono
        samples = pack(f"<{2 * len(mono)}h", *(sample for value in mono for sample in (value, value)))
    args.source.write_bytes(samples)
    archive = ArchiveStretch(samples)
    archive.imports[0x5D05CC] = signed_remainder
    independent = NativeStretch(args.keylock_library, channels)
    speeds = (0.75, 1.25) if args.moving_tempo else (args.speed,)
    probe = MusicalScratch(archive, channels, {speed: stretched_chunks(archive, speed) for speed in speeds},
                           stereo=args.stereo_wav is not None)
    try:
        if args.long_return:
            compare_long_return(probe, args)
            return
        if args.moving_tempo:
            compare_moving_release(probe, args, independent)
            return
        for report, width, motion, sync, hold in product(
            (44100, 44370, 66086), (64, 96, 128), (-0.5, 0, 0.5), (False, True), (1, 8)
        ):
            case = probe.measure_loop(report, width, motion, sync, True, hold, args.speed, True)
            isolate = independent if motion == 0 and hold == 8 else None
            resident, resident_pcm, _ = compare(case, args.native, args.source, False, isolate)
            streamed, streamed_pcm, _ = compare(case, args.native, args.source, True, None)
            assert resident_pcm == streamed_pcm, (report, width, motion, sync, hold)
            print(json.dumps(dict(report=report, block=width, motion=motion, sync=sync, hold=hold,
                                  rate=args.speed, percussive=args.percussive, entry=case["resume"],
                                  archive_gain_samples=case["archive_gain_samples"],
                                  cache_reads=case["after"][0]["reads"], resident=resident, streamed=streamed)),
                  flush=True)
    finally:
        probe.close()
        archive.accelerate.close()


if __name__ == "__main__":
    main()
