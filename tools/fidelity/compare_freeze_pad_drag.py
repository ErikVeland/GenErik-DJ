"""Compare the TDJ1 and GenErik Freeze drag on the same stereo PCM."""

import argparse
from array import array
from hashlib import sha256
from itertools import product
import json
from math import log10, sqrt
from os import environ
from pathlib import Path
from struct import iter_unpack, pack
from subprocess import check_output, run
from sys import executable
from tempfile import TemporaryDirectory
import wave

from arm_hotcue_launch import arm, get
from arm_key_lock_cache import CHUNK_FRAMES, OVERLAP_FRAMES, CacheReplay
from arm_scrolling_freeze_pad_mix import MovedLiftMixer, OUTPUT_FRAME, PREROLL, SAVED_FRAME
import compare_key_lock
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float

PCM_SCALE = 1 << 24
PRE_DRAG = 256
SOURCE_FRAMES = 300_000


class MusicMixer(MovedLiftMixer):
    base_tick = 0
    tagged_pcm = False

    def seed(self, frame, _left, _right, following_frames=4096, *, stretched=False):
        index = int(stretched)
        speed = self.playback_rate if stretched else 1
        first = (frame - PREROLL) // CHUNK_FRAMES
        last = (frame + following_frames) // CHUNK_FRAMES
        if stretched:
            first = max(first, min(self.stretched))
        for chunk in range(first, last + 1):
            self.cache_block(index, chunk, speed, 0)
            cache = self.caches[index]
            slot = get(cache + 0x30B94)[0] - 1
            if stretched:
                channels = (channel.tobytes() for channel in self.stretched[chunk])
            else:
                start = chunk * CHUNK_FRAMES
                stereo = self.samples[start:start + CHUNK_FRAMES]
                assert len(stereo) == CHUNK_FRAMES
                channels = (pack(f"<{CHUNK_FRAMES}i", *(sample * 512 for sample in samples))
                            for samples in zip(*stereo))
            for pointer, pcm in zip(get(cache + 0x25000 + slot * 0x30 + 8, 2), channels, strict=True):
                arm.mem_write(pointer, pcm)


def archive_stretch_records(mixer, cue_frame):
    speed = mixer.playback_rate
    cue = int(word_float(float_word(cue_frame / speed)))
    first = (cue - int(PREROLL / speed)) // CHUNK_FRAMES
    last = (cue + 3584 + 512 + 1024 + 4096) // CHUNK_FRAMES
    worker = CacheReplay(mixer.archive)
    records = {}
    try:
        for chunk in range(first, last + 1):
            events = [("stretch", 0, chunk)]
            if chunk == first:
                events.insert(0, ("pre-roll", 0, chunk))
            worker.read(chunk, speed, events)
            records[chunk] = tuple(array("i", channel) for channel in worker.pcm(chunk, speed))
    finally:
        worker.close()
    return records


def prepare_stretch(mixer, library, fixture_path=None, *, cue_frame=SAVED_FRAME):
    import numpy as np
    from compare_native_key_lock_cache import native_records

    records = mixer.stretched = archive_stretch_records(mixer, cue_frame)
    first = min(records)
    reference = np.array(list(records.values()), dtype=np.float64)
    native, work = native_records(library, mixer.archive.pcm, first, mixer.playback_rate, len(records))
    errors = np.linalg.norm(native - reference, axis=(1, 2)) / np.linalg.norm(reference, axis=(1, 2))
    assert max(errors) < 5e-5, errors
    if fixture_path is not None:
        timeline = np.concatenate([record[:, :CHUNK_FRAMES] for record in native[:-1]] + [native[-1]], axis=1)
        assert timeline.shape[1] == len(records) * CHUNK_FRAMES + OVERLAP_FRAMES
        fixture_path.write_bytes(np.rint(timeline.T).astype("<i4").tobytes())
    return dict(first_chunk=first, records=len(records), maximum_relative_rms=float(max(errors)), **work)


def host_capture(binary, source, block, duration, streamed, speed, prepared=None, environment=None):
    mode = "freeze-pad-drag-keylock" if prepared is not None else "freeze-pad-drag"
    command = [binary, mode, source, str(block), str(duration), str(int(streamed)), str(speed)]
    if prepared is not None:
        command.append(str(int(prepared)))
    process = run(command, capture_output=True, env=environment)
    if process.returncode:
        raise RuntimeError(f"{mode} exited with {process.returncode}: {process.stderr.decode().strip()}")
    fields = ("pad", "scratch", "outgoing_at_lift", "continuation", "deadline", "settled_cursor")
    track = dict(zip(fields, map(float, process.stderr.split()), strict=True))
    return track, list(iter_unpack("<2f", process.stdout))


def inner(left, right):
    return sum(a * b for pair_a, pair_b in zip(left, right, strict=True) for a, b in zip(pair_a, pair_b))


def differences(reference, candidate):
    reference_power = inner(reference, reference)
    candidate_power = inner(candidate, candidate)
    assert min(reference_power, candidate_power) > 0
    error_power = sum((a - b) ** 2 for pair_a, pair_b in zip(reference, candidate, strict=True)
                      for a, b in zip(pair_a, pair_b))
    return dict(level_db=10 * log10(candidate_power / reference_power),
                relative_rms=sqrt(error_power / reference_power),
                correlation=inner(reference, candidate) / sqrt(reference_power * candidate_power))


def compare(binary, source, capture, block, duration, speed, prepared=None, environment=None):
    archive, pad, drag = capture
    key_lock = prepared is not None
    host, candidate = host_capture(binary, source, block, duration, False, speed, prepared, environment)
    assert (host, candidate) == host_capture(binary, source, block, duration, True, speed, prepared, environment)
    assert host["scratch"] == archive["anchor_frame"] - PREROLL
    assert abs(host["outgoing_at_lift"] - archive["outgoing_at_lift"]) < 1
    continuation = archive["continuation"]
    settled = archive["settled_cursor"]
    if key_lock:
        continuation = (archive["replacement_source"] + PREROLL) * archive["cache_speed"]
        settled *= archive["cache_speed"]
        assert abs(host["continuation"] - continuation) < 0.001, (host, archive)
    else:
        assert host["continuation"] == continuation
    assert abs(host["settled_cursor"] - settled) <= 1.001, (host, archive)
    assert host["deadline"] == archive["deadline"] - OUTPUT_FRAME
    reference = [(l / PCM_SCALE, r / PCM_SCALE) for l, r in pad + drag]
    assert len(reference) == len(candidate) == PRE_DRAG + duration + 1024
    gain_window = slice(PRE_DRAG + 256, PRE_DRAG + duration) if key_lock else slice(PRE_DRAG)
    before, other = reference[gain_window], candidate[gain_window]
    # The host records the master bus. The archive records the deck bus.
    gain = inner(before, other) / inner(other, other)
    assert abs(gain - 1) < 0.001
    candidate = [(gain * l, gain * r) for l, r in candidate]
    deadline = PRE_DRAG + archive["deadline"] - OUTPUT_FRAME - 512
    spans = dict(pad=(0, PRE_DRAG), drag_entry=(PRE_DRAG, PRE_DRAG + 256),
                 scratch=(PRE_DRAG + 256, PRE_DRAG + duration),
                 lift_fade=(deadline - PREROLL, deadline), continuation=(deadline + 64, len(reference) - 8))
    windows = {name: differences(reference[start:end], candidate[start:end])
               for name, (start, end) in spans.items()}
    start, end = spans["continuation"]
    settled_lag = min(range(-8, 9),
                      key=lambda lag: differences(reference[start:end], candidate[start + lag:end + lag])["relative_rms"])
    short_cache = environment is not None and "GENERIK_FIDELITY_SHORT_FREEZE_CACHE" in environment
    if short_cache:
        assert all(windows[name]["relative_rms"] < 0.006 for name in ("pad", "drag_entry", "scratch")), windows
        assert all(l or r for l, r in candidate[spans["lift_fade"][0]:])
    elif not key_lock or environment is not None:
        assert settled_lag == 0
        assert all(row["relative_rms"] < 0.006 for row in windows.values()), windows
    result = dict(block=block, duration=duration, host_gain=gain, speed=speed,
                archive_scratch=archive["anchor_frame"] - PREROLL,
                archive_lift_frame=archive["outgoing_at_lift"], archive_continuation=continuation,
                archive_settled_cursor=settled,
                archive_deadline=archive["deadline"] - OUTPUT_FRAME, host=host,
                windows=windows, settled_lag=settled_lag,
                settled_aligned=differences(reference[start:end], candidate[start + settled_lag:end + settled_lag]))
    if key_lock:
        result.update(prepared=prepared, archive_return_cache_frame=archive["replacement_source"],
                      archive_requested_source=archive["continuation_source"])
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive")
    parser.add_argument("binary")
    parser.add_argument("excerpts", nargs="+")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--varispeed", action="store_true")
    mode.add_argument("--key-lock", action="store_true")
    parser.add_argument("--cache-library", type=Path)
    parser.add_argument("--cache-probe", type=Path)
    parser.add_argument("--publish-cache", action="store_true")
    args = parser.parse_args()
    if args.key_lock and args.cache_library is None:
        parser.error("--key-lock requires --cache-library for the native cache comparison.")
    if (args.cache_probe or args.publish_cache) and not args.key_lock:
        parser.error("Cache delivery comparisons require --key-lock.")
    capture = Path(__file__).with_name("arm_scrolling_freeze_pad_mix.py")
    template = json.loads(check_output([executable, capture, args.archive, "--capture"], text=True))[0]
    archive = ArchiveStretch(b"")
    try:
        mixer = MusicMixer(archive)
        mixer.key_lock = args.key_lock
        with TemporaryDirectory(prefix="generik-freeze-drag-") as directory:
            source = Path(directory) / "stereo.s16le"
            fixture = Path(directory) / "stretch.i32" if args.cache_probe or args.publish_cache else None
            for excerpt in map(Path, args.excerpts):
                with wave.open(str(excerpt), "rb") as reader:
                    assert (reader.getnchannels(), reader.getsampwidth(), reader.getframerate()) == (2, 2, RATE)
                    pcm = reader.readframes(SOURCE_FRAMES)
                assert len(pcm) == 4 * SOURCE_FRAMES
                compare_key_lock.SOURCE_FRAMES = SOURCE_FRAMES
                archive.pcm = pcm
                mixer.samples = list(iter_unpack("<hh", pcm))
                source.write_bytes(pcm)
                speeds = (0.8, 1.25) if args.varispeed or args.key_lock else (1,)
                for speed in speeds:
                    mixer.playback_rate = word_float(float_word(speed))
                    if args.key_lock:
                        cache = prepare_stretch(mixer, args.cache_library, fixture)
                        print(json.dumps(dict(excerpt=excerpt.name, speed=speed, cache=cache)))
                    variants = [(args.binary, mode, None, None) for mode in ((False, True) if args.key_lock else (None,))]
                    if fixture is not None:
                        env = dict(environ,
                                   GENERIK_FIDELITY_CACHE_FIRST=str(cache["first_chunk"] * CHUNK_FRAMES))
                        if args.cache_probe:
                            control = dict(env, GENERIK_FIDELITY_CACHE_PCM32=str(fixture))
                            variants.append((args.cache_probe, True, control, "cache_probe"))
                        if args.publish_cache:
                            published = dict(env, GENERIK_FIDELITY_PUBLISHED_LOOP_PCM32=str(fixture))
                            variants.append((args.binary, True, published, "published_cache"))
                            short = dict(published, GENERIK_FIDELITY_SHORT_FREEZE_CACHE="1600")
                            variants.append((args.binary, True, short, "short_published_cache"))
                    digest = sha256(pcm).hexdigest()
                    for block, duration in product((64, 128, 256), (512, 3584)):
                        reference = mixer.capture_drag(template, block, duration, False)
                        for probe, prepared, env, delivery in variants:
                            row = compare(probe, source, reference, block, duration, speed, prepared, env)
                            if delivery:
                                row[delivery] = True
                            print(json.dumps(dict(excerpt=excerpt.name, pcm_sha256=digest, **row)))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
