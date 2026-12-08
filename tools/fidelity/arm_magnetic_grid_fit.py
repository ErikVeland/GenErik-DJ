"""Replay the TDJ1 magnetic grid scorer on supplied event times."""

import json
from math import exp, floor, fmod
from random import Random
from struct import pack, unpack

from arm_hotcue_launch import arm, get, pair, put, regs, sentinel, stack
from compare_key_lock import ArchiveStretch, float_word, word_float
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP


class MagneticFit(ArchiveStretch):
    def __init__(self):
        super().__init__(b"")
        self.imports.update({
            0x5D01CC: self.runtime_noop,
            0x5D01EC: self.allocate,
            0x5D051C: lambda value, *_: unpack("<II", pack("<q", int(word_float(value)))),
            0x5D0A0C: lambda value, *_: float_word(exp(word_float(value))),
            0x5D0ACC: self.fmod_double,
            0x5D0ADC: lambda left, right, *_: float_word(fmod(word_float(left), word_float(right))),
        })
        self.passes = []
        self.phase_trace = {}
        self.commit = None
        arm.hook_add(UC_HOOK_CODE, self.sort_floats, begin=0x5CFD8C, end=0x5CFD8C)
        arm.hook_add(UC_HOOK_CODE, self.capture_pass, begin=0x33CE00, end=0x33CE00)
        arm.hook_add(UC_HOOK_CODE, self.capture_phase_seed, begin=0x33D06C, end=0x33D06C)
        arm.hook_add(UC_HOOK_CODE, self.capture_phase_bins, begin=0x33D208, end=0x33D208)
        arm.hook_add(UC_HOOK_CODE, self.capture_phase_winner, begin=0x33D2A0, end=0x33D2A0)
        for address in (0x5BE8C, 0x5AEBE):
            arm.hook_add(UC_HOOK_CODE, self.capture_commit, begin=address, end=address)

    @staticmethod
    def fmod_double(left_low, left_high, right_low, right_high):
        left, right = unpack("<dd", pack("<IIII", left_low, left_high, right_low, right_high))
        return unpack("<II", pack("<d", fmod(left, right)))

    @staticmethod
    def sort_floats(cpu, _address, _size, _data):
        first, end = (cpu.reg_read(reg) for reg in regs[:2])
        count = (end - first) // 4
        if count:
            values = unpack(f"<{count}f", cpu.mem_read(first, count * 4))
            cpu.mem_write(first, pack(f"<{count}f", *sorted(values)))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def capture_pass(self, cpu, _address, _size, _data):
        _, center, radius, size = (cpu.reg_read(reg) for reg in regs)
        self.passes.append([word_float(center), word_float(radius), size])

    def capture_phase_seed(self, cpu, _address, _size, _data):
        self.phase_trace["seed"] = word_float(cpu.reg_read(regs[2]))

    def capture_phase_bins(self, cpu, _address, _size, _data):
        base, = get(cpu.reg_read(UC_ARM_REG_SP) + 0x40)
        self.phase_trace["bins"] = list(map(word_float, get(base, 128)))

    def capture_phase_winner(self, cpu, _address, _size, _data):
        winner = cpu.reg_read(regs[1])
        self.phase_trace["winner"] = None if winner == 0xFFFFFFFF else winner

    def capture_commit(self, cpu, address, _size, _data):
        if address == 0x5BE8C:
            _, _, bpm, low = (cpu.reg_read(reg) for reg in regs)
            high, = get(cpu.reg_read(UC_ARM_REG_SP))
            self.commit = {"bpm": word_float(bpm), "anchor_ticks": pair(low, high)}
        cpu.reg_write(UC_ARM_REG_PC, sentinel | 1)

    def vector(self, data, location):
        address = self.allocate(max(64, len(data)))
        arm.mem_write(address, data)
        end = address + len(data)
        put(location, address, end, end)

    def fit(self, events, guide, weights=None):
        weights = [1] * len(events) if weights is None else weights
        records = (pack("<dff", time, weight, 0) for time, weight in zip(events, weights, strict=True))
        return self.fit_records(b"".join(records), guide)

    def fit_records(self, records, guide, *, saved_bpm=124, saved_anchor=2048, analysis_bpm=123):
        self.passes.clear()
        self.phase_trace.clear()
        self.commit = None
        engine = self.allocate(0x800)
        guide_vector = self.allocate(12)
        self.vector(pack(f"<{len(guide)}f", *guide), guide_vector)
        put(engine + 0x7CC, guide_vector)
        self.call(0x340BFC, guide_vector)
        guess = arm.reg_read(regs[0])
        arm.mem_write(stack, bytes(0x1D0))
        self.vector(records, stack + 0x28)
        # Supply the saved analysis and manual grid fields for one track.
        put(stack + 0xC0, float_word(analysis_bpm), float_word(saved_bpm),
            saved_anchor & 0xFFFFFFFF, saved_anchor >> 32, -1, -1)
        put(stack + 0xF4, engine, 7, guess)
        # Enter after event detection and stop at the grid writer or the cleanup path.
        self.call(0x5AC28)
        bpm, phase = map(word_float, get(stack + 0x20, 2))
        return {
            "guide_bpm": word_float(guess),
            "candidate": {"bpm": bpm, "phase_seconds": phase} if self.passes else None,
            "passes": self.passes.copy(),
            "commit": self.commit,
        }


def single(value):
    return word_float(float_word(value))


def tempo_pass(events, center, radius, count):
    lower, upper = single(center - radius), single(center + radius)
    step = single(single(upper - lower) / (count - 1))
    rank_step = single(1 / (len(events) - 1))
    best_bpm, best_score = center, 0
    for index in range(count):
        bpm = single(lower + single(index * step))
        period = single(60 / bpm)
        phases = sorted(single(single(fmod(event, period)) / period) for event in events)
        offset_sum, squared_sum = 0.0, 0.0
        for rank, phase in enumerate(phases):
            offset = single(phase - single(rank * rank_step))
            offset_sum = single(offset_sum + offset)
            squared_sum = single(squared_sum + single(offset * offset))
        mean = single(offset_sum / len(events))
        centered_sum = single(squared_sum - single(mean * single(mean * len(events))))
        variance = single(centered_sum / (len(events) - 1))
        if variance > best_score:
            best_bpm, best_score = bpm, variance
    return best_bpm


def verify_tempo(events, result):
    center = result["guide_bpm"]
    for radius, count, entry in zip((25, 1.25, single(0.05)), (501, 101, 101), result["passes"], strict=True):
        assert entry == [center, radius, count], (events, entry, center, radius, count)
        center = tempo_pass(events, center, radius, count)
    assert center == result["candidate"]["bpm"], (events, center, result)


def phase_bins(event_phases, weights):
    bins = [0.0] * 128
    for phase, weight in zip(event_phases, weights, strict=True):
        center = max(0, min(127, floor(single(phase * 128))))
        for offset in range(-5, 6):
            index = (center + offset) % 128
            weight_at_bin = single(single(weight) * single(1 - single(abs(offset) / 5)))
            bins[index] = single(bins[index] + weight_at_bin)
    return bins


def preferred_phase_bin(bins, guide, period):
    predicted = single(guide[0])
    residual_sum = 0.0
    for mark in guide[1:]:
        predicted = single(predicted + period)
        residual_sum = single(residual_sum + single(single(mark) - predicted))
    guide_phase = single(fmod(single(single(guide[0]) + single(residual_sum / len(guide))), period))
    if guide_phase < 0:
        guide_phase = single(guide_phase + period)
    center = int(single(single(guide_phase / period) * 128))
    best_score = 0.0
    winner = None
    for index, strength in enumerate(bins):
        distance = (center - index) / 128
        if distance >= 0.5:
            distance -= 1
        elif distance < -0.5:
            distance += 1
        preference = max(0, 1 - 4 * abs(distance))
        score = single(strength * preference * preference)
        if score > best_score:
            best_score, winner = score, index
    return winner


def phase_seed(events, period):
    phases = sorted(single(single(fmod(time, period)) / period) for time in events)
    width = len(phases) // 8
    padded = phases + phases[:width]
    best_span, center = 10_000_000, 0.0
    for index, phase in enumerate(phases):
        span = single(padded[index + width] - phase)
        if span < best_span:
            best_span = span
            center = single(fmod(padded[index + width // 2], 1))
    return single(period * center)


def verify_phase(events, guide, fit, phase_trace, weights=None):
    period = single(60 / fit["bpm"])
    event_phases = [single(single(fmod(single(time), period)) / period) for time in events]
    weights = [1] * len(events) if weights is None else weights
    bins = phase_bins(event_phases, weights)
    assert bins == phase_trace["bins"], (events, fit)
    seed = phase_seed(events, period)
    assert seed == phase_trace["seed"], (events, fit, seed, phase_trace["seed"])
    winner = preferred_phase_bin(bins, guide, period)
    assert winner == phase_trace["winner"], (events, fit, winner, phase_trace["winner"])
    guide_beat = floor(single(single(guide[0]) / period))
    beat_in_bar = guide_beat - 4 * int(guide_beat / 4)
    start = seed if winner is None else single(period * single(beat_in_bar + winner / 128))
    phase = single(start / period)
    residual_sum = weight_sum = 0.0
    for event_phase in event_phases:
        delta = single(event_phase - phase)
        delta = single(delta + 1) if delta < -0.5 else delta
        delta = single(delta - 1) if delta >= 0.5 else delta
        weight = single(1 - min(1, single(abs(delta) * 64)))
        weight = single(weight * weight)
        weight_sum = single(weight_sum + weight)
        residual_sum = single(residual_sum + single(delta * weight))
    if weight_sum > 0:
        phase = single(phase + single(residual_sum / weight_sum))
    actual = single(period * phase)
    assert actual == fit["phase_seconds"], (events, guide, fit, actual)
    return winner


def verify_anchor(guide, result):
    fit = result["candidate"]
    first = single(guide[0])
    guide_bar = (single(guide[-1]) - first) * (4 / (len(guide) - 1))
    guide_bpm = 60 / (guide_bar / 4)
    if fit is None:
        assert result["commit"] == {"bpm": result["guide_bpm"], "anchor_ticks": 0}
        return
    if 0.9 < guide_bpm / fit["bpm"] < 1.1:
        beat_period = 60 / fit["bpm"]
        bar_period = 4 * beat_period
        phase = fit["phase_seconds"]
        guide_phase = first - int(first / bar_period) * bar_period
        fit_phase = phase - int(phase / bar_period) * bar_period
        distance = guide_phase - fit_phase
        offset = 0.0
        if abs(distance) > beat_period / 2:
            step = beat_period if distance > 0 else -beat_period
            while abs(distance - offset) > beat_period / 2:
                offset += step
        expected = {"bpm": fit["bpm"], "anchor_ticks": int(single(single(phase + offset) * 44100))}
    else:
        guide_phase = first - int(first / guide_bar) * guide_bar
        expected = {"bpm": single(guide_bpm), "anchor_ticks": int(guide_phase * 44100)}
    assert result["commit"] == expected, (guide, result, expected)


def verify_phase_cases(scorer):
    guide = [4 + beat * 0.5 for beat in range(4)]
    half_beats = [4.04 + beat * 0.25 for beat in range(8)]
    beyond_preference = [4.28 + beat * 0.5 for beat in range(4)]
    cases = (
        ("weighted_offbeats", half_beats, guide, [1, 6] * 4, 10, 1763),
        ("guide_on_offbeats", half_beats, [mark + 0.28 for mark in guide], [1, 6] * 4, 74, 12788),
        ("no_preferred_bin", beyond_preference, guide, [1] * 4, None, -9701),
        ("bar_edge", [4.006 + beat * 0.5 for beat in range(4)], [mark - 0.01 for mark in guide], [1] * 4, 1, 88372),
        (
            "beat_edge", [4.49, 4.511, 5.49, 5.511, 6.49, 6.511, 7.49, 7.511],
            [mark + 0.49 for mark in guide], [2, 1] * 4, 0, 22055,
        ),
        ("zero_weights", beyond_preference, guide, [0] * 4, None, -9701),
        ("half_beat_boundary", [mark + 0.25 for mark in guide], guide, [1] * 4, None, 11025),
    )
    results = {}
    for name, events, marks, weights, bin_index, anchor in cases:
        result = scorer.fit(events, marks, weights)
        verify_tempo(events, result)
        winner = verify_phase(events, marks, result["candidate"], scorer.phase_trace, weights)
        verify_anchor(marks, result)
        raw_winner = max(range(128), key=scorer.phase_trace["bins"].__getitem__)
        assert winner == bin_index and result["commit"]["anchor_ticks"] == anchor, (name, winner, result)
        results[name] = {
            "events_seconds": events, "event_weights": weights, "guide_seconds": marks,
            "raw_phase_bin": raw_winner if any(weights) else None, "selected_phase_bin": winner,
            "seed_seconds": scorer.phase_trace["seed"], **result,
        }
    assert results["weighted_offbeats"]["raw_phase_bin"] == 74
    return results


def main():
    scorer = MagneticFit()
    guide = [4 + beat * 0.5 for beat in range(4)]
    shifted_guide = [mark + 0.04 for mark in guide]

    def pulse(bpm, offset=0.04):
        return [4 + offset + beat * 60 / bpm for beat in range(4)]

    cases = (
        ("straight", pulse(120), guide, 120, 1763),
        ("slow", pulse(60 / 0.51, 0.02), guide, 117.647, 87152),
        ("three_events", [4.04, 4.54, 5.54], guide, 120, 1763),
        ("two_events", [4.04, 4.54], guide, 120, 0),
        ("no_events", [], shifted_guide, 120, 0),
        ("offbeats", [4.04 + beat * 0.25 for beat in range(7)], guide, 120, 1763),
        ("conflicting", [4.04, 4.41, 5.05, 5.4], guide, 122.449, 5292),
        ("slow_fit_inside", pulse(109.25), guide, 109.25, None),
        ("slow_fit_outside", pulse(108.75), shifted_guide, 120, 1763),
        ("fast_fit_inside", pulse(133.1), guide, 133.1, None),
        ("fast_fit_outside", pulse(133.6), shifted_guide, 120, 1763),
    )
    results = {}
    for name, events, marks, bpm, anchor in cases:
        result = scorer.fit(events, marks)
        assert result["guide_bpm"] == 120, (name, result)
        assert (result["candidate"] is None) == (len(events) < 3), (name, result)
        if len(events) >= 3:
            verify_tempo(events, result)
            verify_phase(events, marks, result["candidate"], scorer.phase_trace)
        else:
            assert not result["passes"], (name, result)
        verify_anchor(marks, result)
        assert abs(result["commit"]["bpm"] - bpm) < 0.002, (name, result)
        if anchor is not None:
            assert result["commit"]["anchor_ticks"] == anchor, (name, result)
        results[name] = {"events_seconds": events, "guide_seconds": marks, **result}

    results.update(verify_phase_cases(scorer))
    rng = Random(756)
    for index in range(72):
        period = rng.uniform(0.3, 0.9)
        guide = [4 + beat * period for beat in range(4)]
        events = sorted(3 + 3 * rng.random() for _ in range(rng.randint(3, 24)))
        weights = [rng.uniform(0, 2) for _ in events] if index >= 48 else None
        result = scorer.fit(events, guide, weights)
        verify_tempo(events, result)
        verify_phase(events, guide, result["candidate"], scorer.phase_trace, weights)
        verify_anchor(guide, result)
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
