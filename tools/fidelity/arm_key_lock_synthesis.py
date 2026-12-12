"""Reconstruct TDJ1 saved-loop cache PCM on its observed fill schedule."""

import argparse
from hashlib import sha256
import json
from pathlib import Path
from struct import unpack
import wave

import numpy as np
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_R8, UC_ARM_REG_R10, UC_ARM_REG_SP

from arm_hotcue_launch import arm, get, regs
from arm_key_lock_cache import CacheReplay, CHUNK_FRAMES, OVERLAP_FRAMES, SLOTS
from arm_key_lock_phase import PhaseTrace, fixture_pcm, read_array
import compare_key_lock
from compare_key_lock import ArchiveStretch, RATE, SOURCE_FRAMES, float_word, word_float
from key_lock_source import AnalysisFFT, cache_records, rate_geometry, raw_analysis_windows
from key_lock_spectrum import SpectrumResynthesis
from key_lock_synthesis import HermiteResampler, OverlapAdd, inverse_fft_samples, stereo_samples


CACHE_FRAMES = CHUNK_FRAMES + OVERLAP_FRAMES
TRACED_SPEEDS = (0.8, 1.25, 1.5)


class SynthesisTrace(PhaseTrace):
    def __init__(self):
        super().__init__()
        self.windows = ([], [])
        self.normalisations = []
        self.hops = []
        self.drains = []
        self.conversions = []
        self.chunk = None
        self.hooks.extend(
            arm.hook_add(UC_HOOK_CODE, callback, begin=address, end=address)
            for address, callback in (
                (0x29D30E, self.window),
                (0x29D332, self.window),
                (0x29D348, self.normalise),
                (0x29D358, self.save_hop),
                (0x29DB98, self.start_drain),
                (0x29B368, self.resample),
                (0x29DC56, self.end_drain),
                (0x292588, self.convert),
            )
        )

    def window(self, cpu, address, _size, _unused):
        _, weights, count = (cpu.reg_read(reg) for reg in regs[:3])
        self.windows[int(address == 0x29D332)].append(read_array(weights, count))

    def normalise(self, cpu, _address, _size, _unused):
        _, gain, count = (cpu.reg_read(reg) for reg in regs[:3])
        self.normalisations.append(read_array(gain, count))

    def save_hop(self, cpu, _address, _size, _unused):
        _, source, bytes_to_copy = (cpu.reg_read(reg) for reg in regs[:3])
        self.hops.append(read_array(source, bytes_to_copy // 4))

    def start_drain(self, cpu, _address, _size, _unused):
        state, _, count = (cpu.reg_read(reg) for reg in regs[:3])
        assert 0 < count <= 11000
        self.drains.append({"lanes": np.stack([read_array(p, count) for p in get(state + 0x10, 2)])})

    def resample(self, cpu, _address, _size, _unused):
        state, source, count = (cpu.reg_read(reg) for reg in regs[:3])
        assert get(state + 0x44)[0] == 1
        frame = cpu.reg_read(UC_ARM_REG_SP)
        prior = get(state + 4)[0]
        self.drains[-1].update(
            ratio=word_float(get(frame)[0]),
            position=unpack("<d", arm.mem_read(state + 0x3C, 8))[0],
            stereo=np.stack([read_array(p, count) for p in get(source, 2)]),
            history=np.stack([read_array(p - 12, 3) for p in get(prior, 2)]),
        )

    def end_drain(self, cpu, _address, _size, _unused):
        count = cpu.reg_read(UC_ARM_REG_R10)
        pointers = get(cpu.reg_read(UC_ARM_REG_R8), 2)
        self.drains[-1].update(pointers=pointers, output=np.stack([read_array(p, count) for p in pointers]))

    def convert(self, cpu, _address, _size, _unused):
        source, count, high, destination = (cpu.reg_read(reg) for reg in regs)
        assert high == 0 and 0 < count <= 11000
        self.conversions.append((self.chunk, len(self.drains) - 1, source, destination, read_array(source, count)))


class SourceTrace(SynthesisTrace):
    def __init__(self):
        super().__init__()
        self.analysis_input = []

    def ctoz(self, args):
        source, stride, _, _, length = args[:5]
        assert stride == 2
        self.analysis_input.append(read_array(source, length * 2))
        super().ctoz(args)


def cache_record(replay, chunk, speed):
    for slot in range(SLOTS):
        record = replay.records + slot * 0x30
        if arm.mem_read(record, 1)[0] and get(record + 0x10)[0] == chunk and get(record + 0x28)[0] == float_word(speed):
            pointers = get(record + 8, 2)
            return pointers, np.stack([read_array(p, CACHE_FRAMES, "<i4") for p in pointers])
    raise AssertionError((chunk, speed))


def check_overlap(trace):
    count = len(trace.inverse_pcm) // 2
    size = len(trace.inverse_pcm[0])
    hop = len(trace.hops[0])
    rates = trace.phase_inputs[0]
    assert len(trace.hops) == len(trace.normalisations) == len(trace.inverse_pcm) == 2 * count
    assert all(len(rows) == 2 * count for rows in trace.windows)
    assert len(trace.phase_inputs) == 2 * count
    assert all(row["input_hop"] == rates["input_hop"] and round(row["ratio"] * row["input_hop"]) == hop
               for row in trace.phase_inputs)
    archive_ola = OverlapAdd(size, hop, rates["input_hop"])
    model_ola = OverlapAdd(size, hop, rates["input_hop"])
    spectral = SpectrumResynthesis(size, rates["input_hop"], hop)
    archive_hops, model_hops = [], []
    for block in range(count):
        lane_pair = slice(2 * block, 2 * block + 2)
        for lane in range(lane_pair.start, lane_pair.stop):
            assert np.array_equal(np.concatenate([windows[lane] for windows in trace.windows]), archive_ola.window)
            assert np.array_equal(trace.normalisations[lane], archive_ola.normalisation)
        archived = archive_ola.add(np.stack(trace.inverse_pcm[lane_pair]))
        assert np.array_equal(archived, np.stack(trace.hops[lane_pair])), ("overlap-add", block)
        forward = [row[1] for row in trace.spectra[4 * block:4 * block + 4:2]]
        _, _, packed = spectral.render(forward, trace.phase_inputs[2 * block]["active_bins"])
        archive_hops.append(archived)
        model_hops.append(model_ola.add(inverse_fft_samples(packed)))
    return archive_hops, model_hops


def check_resampling(trace, archive_hops, model_hops, speed):
    skipped = len(archive_hops) - len(trace.drains)
    assert skipped >= 0
    ratio = np.float32(len(archive_hops[0][0]) * np.float32(speed) / trace.phase_inputs[0]["input_hop"])
    reference = HermiteResampler()
    model = HermiteResampler()
    predicted = []
    for index, (drain, archive, independent) in enumerate(zip(trace.drains, archive_hops[skipped:], model_hops[skipped:], strict=True)):
        assert drain["ratio"] == ratio
        assert np.array_equal(drain["lanes"], archive), ("drain", index)
        stereo = stereo_samples(archive)
        assert np.array_equal(stereo, drain["stereo"]), ("stereo", index)
        assert reference.position == drain["position"] and np.array_equal(reference.previous, drain["history"])
        assert np.array_equal(reference.render(stereo, float(ratio)), drain["output"]), ("Hermite", index)
        predicted.append(model.render(stereo_samples(independent), float(ratio)))
    return predicted, skipped


def check_cache(trace, records, predicted):
    previous = None
    for chunk, pointers, archive in records:
        reference = np.zeros_like(archive)
        candidate = np.zeros_like(archive)
        covered = np.zeros(archive.shape, dtype=bool)
        if previous is not None:
            reference[:, :OVERLAP_FRAMES] = previous[0][:, -OVERLAP_FRAMES:]
            candidate[:, :OVERLAP_FRAMES] = previous[1][:, -OVERLAP_FRAMES:]
            covered[:, :OVERLAP_FRAMES] = True
        for cached_chunk, drain_index, source, destination, raw in trace.conversions:
            if cached_chunk != chunk:
                continue
            for lane, base in enumerate(pointers):
                first = (destination - base) // 4
                last = first + len(raw)
                if not 0 <= first < CACHE_FRAMES:
                    continue
                assert last <= CACHE_FRAMES and not covered[lane, first:last].any()
                drain = trace.drains[drain_index]
                offset = (source - drain["pointers"][lane]) // 4
                window = slice(offset, offset + len(raw))
                assert np.array_equal(raw, drain["output"][lane, window])
                reference[lane, first:last] = np.trunc(raw * 512).astype(np.int32)
                candidate[lane, first:last] = np.trunc(predicted[drain_index][lane, window] * 512).astype(np.int32)
                covered[lane, first:last] = True
        assert covered.all(), ("cache coverage", chunk)
        assert np.array_equal(reference, archive), ("cache integer PCM", chunk)
        error = float(np.linalg.norm(candidate.astype(np.float64) - archive) / np.linalg.norm(archive.astype(np.float64)))
        assert error < 5e-5, ("independent cache PCM", chunk, error)
        previous = (reference, candidate)
        yield candidate, error


def check_source(trace, records, pcm, first, speed):
    source = np.frombuffer(pcm, "<i2").reshape(-1, 2)
    blocks = len(trace.analysis_input) // 2
    size = len(trace.analysis_input[0])
    geometry = rate_geometry(speed)
    window = OverlapAdd(size, geometry.synthesis_hop, geometry.analysis_hop).window
    windows, warmup, early_drain = raw_analysis_windows(source, first, speed, geometry, window)
    assert len(trace.spectra) == blocks * 4
    if early_drain:
        assert trace.drains[0]["lanes"].shape[1] == early_drain
    fft = AnalysisFFT(size)
    fft_error = 0.0
    try:
        for block in range(blocks):
            samples = next(windows)
            original = trace.analysis_input[2 * block:2 * block + 2]
            assert np.array_equal(samples, original), ("source analysis window", block)
            for lane, expected in zip(samples, trace.spectra[4 * block:4 * block + 4:2], strict=True):
                packed = fft.forward(lane)
                if not np.array_equal(packed, expected[1]):
                    original_fft = expected[1].astype(np.complex128)
                    error = float(np.linalg.norm(packed - original_fft) / np.linalg.norm(original_fft))
                    assert error < 5e-7, ("source forward FFT", block, error)
                    fft_error = max(fft_error, error)
    finally:
        fft.close()
    largest = 0.0
    for (chunk, _, original), candidate in zip(records, cache_records(source, first, len(records), speed), strict=True):
        expected = original.astype(np.float64)
        error = float(np.linalg.norm(candidate - expected) / np.linalg.norm(expected))
        assert error < 5e-5, ("PCM-only cache", chunk, error)
        largest = max(largest, error)
    return dict(analysis_blocks=blocks, silent_warmup_blocks=warmup, early_drain_frames=early_drain,
                largest_forward_fft_error=fft_error, largest_relative_error=largest)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", help="pinned TDJ1 executable")
    parser.add_argument("speed", type=float)
    parser.add_argument("fixture", nargs="?", choices=("noise", "tones"))
    parser.add_argument("--wave", type=Path, help="44.1 kHz stereo 16-bit PCM excerpt")
    parser.add_argument("--from-source", action="store_true", help="verify the independent source-only model")
    parser.add_argument("--first-chunk", type=int, help="start a fresh fill at this cache chunk")
    parser.add_argument("--records", type=int, default=4, help="number of consecutive cache records to compare")
    args = parser.parse_args()
    try:
        geometry = rate_geometry(args.speed)
    except ValueError as error:
        parser.error(str(error))
    if geometry is None:
        parser.error("Use a non-unity speed for stretched records.")
    if not args.from_source and args.speed not in TRACED_SPEEDS:
        parser.error("Use --from-source at this speed.")
    if (args.fixture is None) == (args.wave is None):
        parser.error("Select one synthetic fixture or supply a WAV excerpt.")
    if args.first_chunk is not None and args.first_chunk < 0:
        parser.error("Use a cache chunk of zero or greater.")
    if args.records < 1:
        parser.error("Use at least one cache record.")
    if args.wave:
        with wave.open(str(args.wave), "rb") as source:
            assert (source.getframerate(), source.getnchannels(), source.getsampwidth()) == (RATE, 2, 2)
            pcm = source.readframes(SOURCE_FRAMES)
        fixture = args.wave.stem
    else:
        pcm = fixture_pcm(args.fixture)
        fixture = args.fixture

    compare_key_lock.Accelerate = SourceTrace if args.from_source else SynthesisTrace
    archive = ArchiveStretch(pcm)
    tracer = archive.accelerate
    replay = CacheReplay(archive)
    first = args.first_chunk if args.first_chunk is not None else int(30_000 / args.speed) // CHUNK_FRAMES
    receipts, records = [], []
    try:
        for chunk in range(first, first + args.records):
            tracer.chunk = chunk
            events = [("stretch", 0, chunk)]
            if chunk == first:
                events.insert(0, ("pre-roll", 0, chunk))
            expected = events if args.speed in TRACED_SPEEDS or chunk == first else None
            receipts.append(replay.read(chunk, args.speed, expected))
            records.append((chunk, *cache_record(replay, chunk, args.speed)))
        report = dict(fixture=fixture, speed=args.speed, pcm_sha256=sha256(pcm).hexdigest(), cache=receipts)
        if args.speed in TRACED_SPEEDS:
            archive_hops, model_hops = check_overlap(tracer)
            predicted, skipped = check_resampling(tracer, archive_hops, model_hops, args.speed)
            errors = [error for _, error in check_cache(tracer, records, predicted)]
            report.update(overlap_add_blocks=len(archive_hops), pre_roll_blocks=skipped,
                          resampling_blocks=len(predicted), cache_pcm_errors=errors)
        if args.from_source:
            report["source_check"] = check_source(tracer, records, pcm, first, args.speed)
    finally:
        replay.close()
        tracer.close()
    print(json.dumps(report, indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
