"""Compare a saved-loop Flux handoff with the same stereo music in both engines."""

import argparse
from hashlib import sha256
from itertools import product
import json
from math import ceil, isfinite, log10, sqrt
from os import environ
from pathlib import Path
from struct import iter_unpack, pack, unpack
from subprocess import run
from tempfile import TemporaryDirectory
import wave

from arm_hotcue_launch import arm, beat, deck, get, message, put
from arm_key_lock_cache import CHUNK_FRAMES
from arm_playing_hotcue_keylock import TIMING
from arm_s2mk2_keylock_audio import PCM_SCALE, stretched_chunks
from arm_saved_loop_keylock import LIFT, ORIGIN, PLAY, PREVIEW, SavedLoopKeyLock
from arm_scratch_release_cache import CLOCK, CONTROLLER, words
from compare_key_lock import ArchiveStretch, RATE
from compare_key_lock_stereo import stereo_metrics
from saved_loop_host import expected_peer_sample, varispeed_loop_seam


PROBE_FRAMES = 220500
RATES = (0.8, 1.25, 1.5)
VARISPEED_SEAM_RATES = (0.5, 0.625, 0.8, 1.125, 1.25, 1.375, 1.5)
POSTROLL = 4096


class StereoSavedLoop(SavedLoopKeyLock):
    stereo_pcm = True

    def __init__(self, archive, pcm, stretched=None, *, key_lock=True):
        samples = unpack(f"<{PROBE_FRAMES * 2}h", pcm)
        self.channels = samples[::2], samples[1::2]
        self.key_lock = key_lock
        if not key_lock:
            self.stretched = {}
        elif stretched is None:
            self.stretched = {speed: stretched_chunks(archive, speed) for speed in RATES}
        else:
            self.stretched = stretched
        super().__init__(archive)

    def cache_block(self, index, chunk, speed, tag):
        if index and (not self.key_lock or chunk not in self.stretched[speed]):
            return
        super().cache_block(index, chunk, speed, tag)
        cache = self.caches[index]
        slot = get(cache + 0x30B94)[0] - 1
        record = cache + 0x25000 + slot * 0x30
        if index:
            pcm = self.stretched[speed][chunk]
        else:
            first = chunk * CHUNK_FRAMES
            count = get(record + 0x1C)[0]
            pcm = tuple(pack(f"<{count}i", *(sample * 512 for sample in channel[first:first + count]))
                        for channel in self.channels)
        for pointer, channel in zip(get(record + 8, 2), pcm):
            arm.mem_write(pointer, channel)

    def music(self, speed, sync, flux, block, lift, through=None, *, span=beat):
        delay = 512 if sync else 0
        launch = ORIGIN + delay
        self.prepare(speed, self.key_lock, sync, flux, block, launch, span=span)
        self.archive.call(PREVIEW, deck, CLOCK, 20 * beat, 0, stack_args=(0, 0, 0, 0, 0))
        samples = [[], []]

        def render(frame, replace):
            for channel, fresh in zip(samples, self.mixer_pcm(frame, block, replace)):
                channel.extend(fresh)

        for frame in range(ORIGIN, ORIGIN + lift, block):
            render(frame, False)
        phase = 20 * beat + round((lift - delay) * beat * self.clock_bpm / (60 * RATE))
        put(CLOCK + 0x24, *words(ORIGIN + lift))
        put(TIMING, CLOCK, phase, 0)
        put(message, 0xA6)
        self.archive.call(PLAY, CONTROLLER, CLOCK, TIMING + 4)
        self.archive.call(LIFT, CONTROLLER, message, TIMING)
        assert len(self.installs) == 1 + flux
        assert len(self.resume_beats) == flux
        deadline = self.installs[-1][0] - ORIGIN if flux else None
        destination = round(self.resume_beats[0] * RATE / (2 * beat)) if flux else None
        for frame in range(ORIGIN + lift, ORIGIN + max(lift, deadline or lift, through or lift) + POSTROLL, block):
            render(frame, flux)
        return tuple([sample / PCM_SCALE for sample in channel] for channel in samples), destination, deadline


def host_music(probe, source_path, speed, sync, flux, block, lift, *, key_lock=True, loop_frames=RATE // 2):
    clock = RATE / (2 * (speed if sync else 1))
    press = round(clock * (2 if sync else 1)) - 512 * sync
    expected_peer = expected_peer_sample(True)
    env = {**environ, "GENERIK_FIDELITY_CALLBACK_FRAMES": str(block),
           "GENERIK_FIDELITY_PROMOTED_RATE": str(speed), "GENERIK_FIDELITY_PROMOTED_LOOP_FRAMES": str(loop_frames),
           "GENERIK_FIDELITY_MUSIC_PCM16": str(source_path)}
    if key_lock:
        env["GENERIK_FIDELITY_PROMOTED_KEYLOCK"] = "1"
    else:
        env.pop("GENERIK_FIDELITY_PROMOTED_KEYLOCK", None)
    renders = []
    for streamed in (0, 1):
        args = (6 if flux else 5, 1, int(sync), press, 2 * RATE, streamed, lift)
        process = run([probe, *map(str, args)], env=env, capture_output=True, check=True)
        left, right, peer = zip(*iter_unpack("<3f", process.stdout))
        assert all(sample == expected_peer for sample in peer)
        position, low, high, launch, misses, pending, source, jump, queued, parked, loop = map(
            float, process.stderr.split())
        assert misses == 0 and bool(loop) != flux
        assert launch - press == 512 * sync, (speed, sync, launch, press)
        assert (low, high) == (RATE, RATE + loop_frames)
        aligned = round((jump if pending else queued) * clock - press) if flux else None
        destination = int(source if pending else parked) if flux else None
        renders.append(((left, right), destination, aligned))
    assert renders[0] == renders[1], (speed, sync, flux, block, lift)
    return renders[0]


def energy(stereo):
    return sum(sample * sample for channel in stereo for sample in channel)


def compare_window(archive, native, start, stop):
    a, n = ([channel[start:stop] for channel in stereo] for stereo in (archive, native))
    assert len(a[0]) == len(n[0]) > 0 and all(isfinite(x) for stereo in (a, n) for channel in stereo for x in channel)
    am, nm = stereo_metrics(a), stereo_metrics(n)
    differences = [x - y for old, new in zip(a, n) for x, y in zip(old, new)]
    return {
        "frames": stop - start,
        "rms_difference": sqrt(sum(value * value for value in differences) / len(differences)),
        "channel_balance_difference_db": nm["left_over_right_db"] - am["left_over_right_db"],
        "side_mid_difference_db": nm["side_over_mid_db"] - am["side_over_mid_db"],
        "level_difference_db": 10 * log10(energy(n) / energy(a)),
        "archive_peak_amplitude": max(abs(sample) for ch in a for sample in ch),
        "native_peak_amplitude": max(abs(sample) for ch in n for sample in ch),
        "archive_samples_over_full_scale": sum(abs(sample) > 1 for ch in a for sample in ch),
        "native_samples_over_full_scale": sum(abs(sample) > 1 for ch in n for sample in ch),
        "archive_peak_step": max(abs(u - v) for ch in a for u, v in zip(ch, ch[1:])),
        "native_peak_step": max(abs(u - v) for ch in n for u, v in zip(ch, ch[1:])),
        "archive_silent_frames": sum(l == 0 and r == 0 for l, r in zip(*a)),
        "native_silent_frames": sum(l == 0 and r == 0 for l, r in zip(*n)),
    }


def release_level(stereo, control, start, stop):
    result = []
    for frame in range(start, stop, 64):
        end = min(frame + 64, stop)
        changed = energy([channel[frame:end] for channel in stereo])
        held = energy([channel[frame:end] for channel in control])
        if min(changed, held) > 0:
            result.append(10 * log10(changed / held))
    return result


def compare(archive, pcm, probe, source_path):
    replay = StereoSavedLoop(archive, pcm)
    cases = product(RATES, (False, True), (64, 128), (1024, 2688))
    for speed, sync, block, held in cases:
        lift = ceil(held / block) * block
        archived, source, deadline = replay.music(speed, sync, True, block, lift)
        control_archive, _, _ = replay.music(speed, sync, False, block, lift, through=deadline)
        native, position, aligned = host_music(probe, source_path, speed, sync, True, block, lift)
        control_native, _, _ = host_music(probe, source_path, speed, sync, False, block, lift)
        assert (position, aligned) == (source, deadline), (speed, sync, block, lift, position, aligned, source, deadline)
        for mix, control in zip(native, control_native):
            assert mix[:lift] == control[:lift]
        for mix, control in zip(archived, control_archive):
            assert mix[:lift] == control[:lift]

        boundary = max(lift, deadline - 255)
        windows = {"preview": (lift - 256, lift), "handoff": (boundary, boundary + 256),
                   "settled": (boundary + 384, boundary + POSTROLL)}
        for flux, a, n in ((True, archived, native), (False, control_archive, control_native)):
            row = dict(rate=speed, sync=sync, flux=flux, block=block, lift=lift, source=source if flux else None,
                       deadline=deadline if flux else None,
                       windows={name: compare_window(a, n, *span) for name, span in windows.items()})
            if flux:
                row["archive_release_vs_hold_db"] = release_level(a, control_archive, *windows["handoff"])
                row["native_release_vs_hold_db"] = release_level(n, control_native, *windows["handoff"])
            yield row


def compare_varispeed_seams(archive, pcm, probe, source_path, block):
    replay = StereoSavedLoop(archive, pcm, key_lock=False)
    cases = product(VARISPEED_SEAM_RATES, (0, 512), (beat // 2, beat), (-2, 0, 1))
    for speed, delay, span, offset in cases:
        loop_frames = round(RATE / 2 * span / beat)
        seam = varispeed_loop_seam(loop_frames, delay, speed)
        lift = (int(seam // block) + offset) * block
        sync = bool(delay)
        archived, source, deadline = replay.music(speed, sync, True, block, lift, span=span)
        native, position, aligned = host_music(probe, source_path, speed, sync, True, block, lift,
                                               key_lock=False, loop_frames=loop_frames)
        assert (position, aligned) == (source, deadline), (speed, delay, span, block, lift, source, deadline,
                                                          position, aligned)
        boundary = max(lift, deadline - 255)
        spans = {"pre_lift": (lift - 256, lift), "seam": (round(seam) - 128, round(seam) + 128),
                 "handoff": (boundary, boundary + 256), "settled": (boundary + 512, boundary + 1024)}
        windows = {}
        for name, (start, end) in spans.items():
            metrics = compare_window(archived, native, start, end)
            archive_rms = sqrt(energy([channel[start:end] for channel in archived]) / (2 * (end - start)))
            windows[name] = {**metrics, "relative_rms": metrics["rms_difference"] / archive_rms}
        yield dict(rate=speed, sync=sync, block=block, loop_frames=loop_frames, seam=seam, offset=offset,
                   lift=lift, source=source, deadline=deadline, windows=windows)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("probe", type=Path)
    parser.add_argument("music", type=Path)
    parser.add_argument("--varispeed-seams", action="store_true", help="compare music near Loop Out with Key Lock off")
    parser.add_argument("--callback", type=int, choices=(64, 96, 128), default=64,
                        help="callback size for the varispeed seam comparison")
    args = parser.parse_args()
    with wave.open(str(args.music), "rb") as audio:
        assert (audio.getnchannels(), audio.getsampwidth(), audio.getframerate()) == (2, 2, RATE)
        pcm = audio.readframes(PROBE_FRAMES)
    assert len(pcm) == PROBE_FRAMES * 4

    archive = ArchiveStretch(pcm)
    try:
        with TemporaryDirectory(prefix="generik-fidelity-") as folder:
            source = Path(folder, "source.s16le")
            source.write_bytes(pcm)
            if args.varispeed_seams:
                rows = list(compare_varispeed_seams(archive, pcm, args.probe, source, args.callback))
            else:
                rows = list(compare(archive, pcm, args.probe, source))
    finally:
        archive.accelerate.close()
    print(json.dumps(dict(source_pcm_sha256=sha256(pcm).hexdigest(), sample_rate=RATE, cases=rows), indent=2))


if __name__ == "__main__":
    main()
