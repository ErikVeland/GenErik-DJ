"""Check TDJ1 saved-loop phase propagation and resets at the FFT boundary."""

import argparse
from hashlib import sha256
import json

import numpy as np
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_R6

from arm_hotcue_launch import arm, get, regs
from arm_key_lock_accelerate import Accelerate
from arm_key_lock_cache import CacheReplay, CHUNK_FRAMES
import compare_key_lock
from compare_key_lock import ArchiveStretch, RATE, SOURCE_FRAMES


BIN_COUNT = 2048
TAU = np.float32(2 * np.pi)
PI = TAU / np.float32(2)
NEGATIVE_INVERSE_TAU = np.float32(-1 / (2 * np.pi))


def read_array(address, count=BIN_COUNT, dtype="<f4"):
    return np.frombuffer(arm.mem_read(address, count * 4), dtype=dtype).copy()


def state_array(state, offset):
    return read_array(get(state + offset)[0])


class PhaseTrace(Accelerate):
    def __init__(self):
        self.spectra = []
        self.phase_inputs = []
        self.rotations = []
        self.magnitudes = []
        super().__init__()
        self.hooks = [
            arm.hook_add(UC_HOOK_CODE, callback, begin=address, end=address)
            for callback, address in (
                (self.before_gate, 0x29C210),
                (self.after_gate, 0x29D2A4),
                (self.before_resynthesis, 0x29D556),
            )
        ]

    def close(self):
        for hook in self.hooks:
            arm.hook_del(hook)
        super().close()

    def zrip(self, args):
        _, split, stride, power, direction = args[:5]
        assert (1 << (power - 1), stride) == (BIN_COUNT, 1)
        if direction == 1:
            super().zrip(args)
        real, imaginary = get(split, 2)
        self.spectra.append((direction, read_array(real) + 1j * read_array(imaginary)))
        if direction != 1:
            super().zrip(args)

    def before_gate(self, cpu, _address, _size, _unused):
        state = cpu.reg_read(regs[0])
        previous_ratio = read_array(state + 0x4F8, 1)[0]
        fft_size, input_hop = get(state + 4)[0], get(state + 0xC)[0]
        previous = 0x1C4 if previous_ratio > 1 and input_hop == fft_size // 4 else 0x1C8
        self.magnitudes.append((state_array(state, previous), state_array(state, 0x350)))

    def after_gate(self, cpu, _address, _size, _unused):
        state = cpu.reg_read(UC_ARM_REG_R6)
        self.phase_inputs.append({
            "active_bins": get(state + 0x14)[0],
            "analysis_advance": state_array(state, 0x41C),
            "previous_primary_phase": state_array(state, 0x418),
            "analysis_phase": state_array(state, 0x354),
            "prior_synthesis_phase": state_array(state, 0x430),
            "primary_synthesis_phase": state_array(state, 0x4F0),
            "reset": state_array(state, 0x4F4) > 0,
            "reset_score": state_array(state, 0x504),
            "nominal_advance": state_array(state, 0x50C),
            "ratio": read_array(state + 0x4F8, 1)[0],
        })

    def before_resynthesis(self, cpu, _address, _size, _unused):
        state = cpu.reg_read(UC_ARM_REG_R6)
        count, bin_map, peaks = get(state + 0x30, 3)
        assert 0 < count < BIN_COUNT
        rotation = state_array(state, 0x424) + 1j * state_array(state, 0x428)
        self.rotations.append((read_array(bin_map, dtype="<i4"), read_array(peaks, count, "<i4"), rotation))


def principal_phase(phase):
    shifted = phase + PI
    return (shifted + np.floor(shifted * NEGATIVE_INVERSE_TAU) * TAU) + PI


def assign_anchors(analysis_advance, nominal_advance, peaks):
    spacing = nominal_advance[1]
    count = len(analysis_advance)
    frequency_bin = np.minimum(np.floor(analysis_advance / spacing + np.float32(0.5)), count - 1)
    frequency_bin = np.where(frequency_bin > 0, frequency_bin, np.arange(count)).astype(np.int32)
    anchor_map = []
    anchor = 0
    for frequency in frequency_bin.tolist():
        while anchor + 1 < len(peaks) and abs(frequency - peaks[anchor]) > abs(frequency - peaks[anchor + 1]):
            anchor += 1
        anchor_map.append(peaks[anchor])
        anchor = max(0, anchor - 1)
    return np.array(anchor_map)


def reset_scores(previous, current, anchor_map, peaks):
    difference = np.abs(current - previous)
    scores = []
    for index, peak in enumerate(peaks):
        start = peaks[max(index - 1, 0)]
        outside = np.flatnonzero(anchor_map[start:] > peak)
        end = start + outside[0] if outside.size else BIN_COUNT
        changed = difference[start:end].astype(np.float64) > 1e-7
        old = previous[start:end][changed]
        delta = difference[start:end][changed]
        if delta.size:
            prior_energy = np.cumsum(old * old)[-1]
            changed_energy = np.cumsum(delta * delta)[-1]
            scores.append(changed_energy / (prior_energy + np.float32(1e-24)))
        else:
            scores.append(0)
    return np.array(scores)


def verify_phase(trace):
    count = len(trace.magnitudes)
    assert len(trace.spectra) == count * 4
    assert len(trace.rotations) == len(trace.phase_inputs) == count * 2
    measure = dict(stereo_blocks=count, non_silent_blocks=0, continued_anchors=0, reset_anchors=0,
                   shared_rotation_bins=0, eligible_rotation_bins=0, largest_reset_score_error=0.0,
                   largest_rotation_error=0.0, largest_frequency_error=0.0, largest_spectrum_error=0.0)
    active_bin_counts = set()
    for block in range(count):
        (primary_map, peaks, primary), (side_map, side_peaks, side) = trace.rotations[2 * block:2 * block + 2]
        assert np.array_equal(primary_map, side_map)
        assert np.array_equal(peaks, side_peaks)
        assert np.all(np.diff(peaks) > 0)
        primary_input, side_input = trace.phase_inputs[2 * block:2 * block + 2]
        limit = primary_input["active_bins"]
        assert limit == side_input["active_bins"] == peaks[-1] + 1
        active_bin_counts.add(limit)
        expected_map = assign_anchors(primary_input["analysis_advance"][:limit],
                                      primary_input["nominal_advance"][:limit], peaks.tolist())
        assert np.array_equal(primary_map[1:limit], expected_map[1:])
        assert not np.any(primary_map[limit:])
        old_magnitude, new_magnitude = trace.magnitudes[block]
        scores = reset_scores(old_magnitude, new_magnitude, primary_map, peaks)
        recorded_scores = primary_input["reset_score"][:len(peaks)]
        score_error = float(np.max(np.abs(scores - recorded_scores) / (1 + np.abs(recorded_scores))))
        assert score_error < 1e-5
        reset = scores > 1
        assert np.array_equal(reset, primary_input["reset"][:len(peaks)])
        measure["largest_reset_score_error"] = max(measure["largest_reset_score_error"], score_error)

        fft, ifft = trace.spectra[4 * block:4 * block + 4:2], trace.spectra[4 * block + 1:4 * block + 4:2]
        assert [direction for direction, _ in fft] == [1, 1]
        assert [direction for direction, _ in ifft] == [0xFFFFFFFF, 0xFFFFFFFF]
        analysis = np.stack([values[1:] for _, values in fft]).astype(np.complex128)
        synthesis = np.stack([values[1:] for _, values in ifft]).astype(np.complex128)
        assert not np.any(synthesis[:, limit - 1:])
        if not np.any(analysis):
            assert np.max(np.abs(synthesis)) < 2e-8  # Padding can carry a tiny non-zero floor.
            continue
        assert np.all(np.linalg.norm(synthesis, axis=1) > 0)
        measure["non_silent_blocks"] += 1
        measure["continued_anchors"] += int(np.count_nonzero(~reset))
        measure["reset_anchors"] += int(np.count_nonzero(reset))

        active = slice(1, limit)
        advance = primary_input["analysis_advance"][active].astype(np.float64)
        nominal = primary_input["nominal_advance"][active].astype(np.float64)
        current_phase = primary_input["analysis_phase"][active].astype(np.float64)
        previous_phase = primary_input["previous_primary_phase"][active].astype(np.float64)
        frequency_error = float(np.max(np.abs(np.angle(np.exp(1j * (advance - current_phase + previous_phase))))))
        assert frequency_error < 0.001
        assert np.max(np.abs(advance - nominal)) < np.pi + 0.001
        measure["largest_frequency_error"] = max(measure["largest_frequency_error"], frequency_error)

        prior = primary_input["prior_synthesis_phase"][peaks]
        current = primary_input["analysis_phase"][peaks]
        nominal = primary_input["nominal_advance"][peaks]
        continued = principal_phase(prior + primary_input["analysis_advance"][peaks] * primary_input["ratio"])
        reset_phase = principal_phase(prior + (nominal + principal_phase(current - prior - nominal)))
        primary_angle = np.where(reset, reset_phase, continued) - current
        side_phase = side_input["analysis_phase"][peaks]
        side_angle = (side_input["primary_synthesis_phase"][peaks] +
                      (side_phase - side_input["previous_primary_phase"][peaks])) - side_phase
        measured = np.stack([primary[peaks], side[peaks]])
        predicted = np.exp(1j * np.stack([primary_angle, side_angle]).astype(np.float64))
        rotation_error = float(np.max(np.abs(measured - predicted)))
        assert rotation_error < 5e-5
        measure["largest_rotation_error"] = max(measure["largest_rotation_error"], rotation_error)

        grouped_rotation = np.stack([primary[primary_map[1:]], side[side_map[1:]]])
        reconstructed = analysis * grouped_rotation / (BIN_COUNT * 2)
        error = np.linalg.norm(reconstructed - synthesis, axis=1) / np.linalg.norm(synthesis, axis=1)
        assert float(max(error)) < 1e-7
        measure["largest_spectrum_error"] = max(measure["largest_spectrum_error"], float(max(error)))
        active_analysis = np.abs(analysis[:, :limit - 1])
        meaningful = np.all(active_analysis > np.max(active_analysis, axis=1)[:, None] * 1e-4, axis=0)
        angle_gap = np.abs(np.angle(grouped_rotation[0] * grouped_rotation[1].conj()))
        measure["shared_rotation_bins"] += int(np.count_nonzero(meaningful & (angle_gap[:limit - 1] < 2e-6)))
        measure["eligible_rotation_bins"] += int(np.count_nonzero(meaningful))
    assert measure["non_silent_blocks"] and measure["continued_anchors"] and measure["reset_anchors"]
    measure["active_bins_per_fft"] = sorted(active_bin_counts)
    return measure


def fixture_pcm(fixture):
    if fixture == "noise":
        source = np.random.default_rng(994).integers(-12000, 12001, (SOURCE_FRAMES, 2), dtype=np.int16)
    else:
        time = np.arange(SOURCE_FRAMES) / RATE
        source = np.stack([
            6000 * np.sin(2 * np.pi * 440 * time) + 4000 * np.sin(2 * np.pi * 997 * time),
            5000 * np.sin(2 * np.pi * 440 * time + 0.7) + 4500 * np.sin(2 * np.pi * 1403 * time),
        ], axis=1).astype("<i2")
        source[30_000:30_030] += np.random.default_rng(665).integers(-7000, 7001, (30, 2), dtype=np.int16)
    return source.astype("<i2").tobytes()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", help="pinned TDJ1 executable")
    parser.add_argument("speed", type=float, choices=(0.8, 1.25, 1.5))
    parser.add_argument("fixture", choices=("noise", "tones"))
    parser.add_argument("--baseline", action="store_true", help="replay without tracing")
    args = parser.parse_args()
    pcm = fixture_pcm(args.fixture)
    if not args.baseline:
        compare_key_lock.Accelerate = PhaseTrace
    archive = ArchiveStretch(pcm)
    replay = CacheReplay(archive)
    first = int(30_000 / args.speed) // CHUNK_FRAMES
    receipts = []
    try:
        for chunk in range(first, first + 4):
            events = [("stretch", 0, chunk)]
            if chunk == first:
                events.insert(0, ("pre-roll", 0, chunk))
            receipts.append(replay.read(chunk, args.speed, events))
        measure = None if args.baseline else verify_phase(archive.accelerate)
    finally:
        replay.close()
        archive.accelerate.close()
    print(json.dumps(dict(speed=args.speed, fixture=args.fixture, pcm_sha256=sha256(pcm).hexdigest(),
                          cache=receipts, phase=measure), indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
