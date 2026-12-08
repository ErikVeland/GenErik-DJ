"""Compare TDJ1 event selection with an independent PCM detector."""

import json
from random import Random
from struct import iter_unpack, pack, unpack

from arm_hotcue_launch import arm, get
from arm_magnetic_grid_fit import single
from arm_transient_detector import RATE, TransientDetector, impulse_train, kick_train
from arm_transient_spectrum import (
    FLUX_BINS, HOP, LONG_HOP, WINDOW, compressed_magnitude, fft_plan, half_hann, positive_flux, processed_hops,
    read_floats, spectrum,
)
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_SP


ENVELOPE_LENGTH = 43
BLOCK_HOPS = ENVELOPE_LENGTH * LONG_HOP
COARSE_TICK = single(256 / RATE)
REFINE_RADIUS = 12
AUXILIARY_RADIUS = 34


class EventTrace(TransientDetector):
    def __init__(self):
        super().__init__()
        self.short = []
        self.long = []
        self.low = []
        self.coarse = []
        self.feature_override = None
        for address, capture in (
            (0x360B3E, self.capture_low),
            (0x360BD6, self.capture_flux),
            (0x360C6E, self.capture_flux),
            (0x361272, self.capture_event),
        ):
            arm.hook_add(UC_HOOK_CODE, capture, begin=address, end=address)

    def capture_low(self, cpu, _address, _size, _data):
        value, = read_floats(cpu.reg_read(UC_ARM_REG_SP) + 0xC, 1)
        self.low.append(value)

    def capture_flux(self, cpu, address, _size, _data):
        pointer = cpu.reg_read(UC_ARM_REG_SP) + 0x10
        is_long = address == 0x360C6E
        series = self.long if is_long else self.short
        if self.feature_override is not None:
            expected = self.feature_override[int(is_long)][len(series)]
            cpu.mem_write(pointer, pack("<f", expected))
        value, = read_floats(pointer, 1)
        series.append(value)

    def capture_event(self, cpu, _address, _size, _data):
        pointer = cpu.reg_read(UC_ARM_REG_SP) + 0x10
        self.coarse.append(unpack("<dff", cpu.mem_read(pointer, 16)))

    def trace(self, pcm, feature_override=None):
        self.short.clear()
        self.long.clear()
        self.low.clear()
        self.coarse.clear()
        self.feature_override = feature_override
        records = self.detect(pack(f"<{len(pcm)}f", *pcm), len(pcm), 4096)
        return list(iter_unpack("<dff", records))


def pcm_flux(pcm):
    padded = [0.0] * (WINDOW - HOP) + pcm
    window = half_hann()
    plan = fft_plan()
    previous_short = previous_long = [0.0] * FLUX_BINS
    short, long, low = [], [], []
    for index in range(processed_hops(len(pcm))):
        start = index * HOP
        magnitudes = spectrum(padded[start:start + WINDOW], window, plan)
        compressed = list(map(compressed_magnitude, magnitudes[:FLUX_BINS]))
        low.append(single(single(compressed[0] + compressed[1]) + compressed[2]))
        short.append(single(positive_flux(compressed, previous_short)))
        previous_short = compressed
        if index % LONG_HOP == 0:
            long.append(single(positive_flux(compressed, previous_long)))
            previous_long = compressed
    return short, long, low


def smooth_flux(long):
    previous = 0.0
    output = []
    for value in long:
        output.append(single(0.5 * single(value + previous)))
        previous = value
    return output


def sequential_sum(values):
    total = 0.0
    for value in values:
        total = single(total + value)
    return total


def refined_time(coarse_time, short_block):
    coarse = round(coarse_time * (RATE / 256))
    centre = (coarse % ENVELOPE_LENGTH) * LONG_HOP
    lower = max(0, centre - REFINE_RADIUS)
    upper = min(BLOCK_HOPS - 1, centre + REFINE_RADIUS)
    strongest = max(range(lower, upper), key=short_block.__getitem__, default=centre)
    if short_block[strongest] == 0:
        strongest = centre
    offset = single(((strongest - centre) * HOP - 3 * HOP) / RATE)
    return max(0.0, 2 * single(single(coarse * COARSE_TICK) + offset))


def select_events(short, long):
    assert len(short) == len(long) * LONG_HOP
    envelope = smooth_flux(long)
    history = [0.0] * 7
    coarse, events = [], []
    for start in range(0, len(short), BLOCK_HOPS):
        block = short[start:start + BLOCK_HOPS]
        count = len(block) // LONG_HOP
        offset = start // LONG_HOP
        completed = count == ENVELOPE_LENGTH
        spans = envelope[offset:offset + count]
        threshold = single(single(-1.25 * sequential_sum(spans)) / count)
        for index, value in enumerate(spans):
            left = history[:3]
            peak = history[3]
            tick = offset + index - 4 - int(completed)
            if tick >= -1 and peak > max(*left, *history[4:]):
                rises = [single(peak - left[2]), single(left[2] - left[1]), single(left[1] - left[0])]
                retreat = max(range(3), key=rises.__getitem__)
                time = single((tick - retreat) * COARSE_TICK)
                coarse.append((time, peak, 0.0))
                events.append((refined_time(time, block) if completed else time, peak))
            history = history[1:] + [max(0.0, single(value + threshold))]
    return coarse, events


def finalize(events, low):
    if not events:
        return []
    scale = single(1 / max(weight for _, weight in events))
    records = []
    for time, weight in sorted(events, key=lambda event: event[0]):
        if records and time == records[-1][0]:
            continue
        centre = int(time * RATE / HOP)
        first = max(0, centre - AUXILIARY_RADIUS)
        end = min(len(low), centre + AUXILIARY_RADIUS + 1)
        change = sequential_sum(-low[index] if index < centre else low[index] for index in range(first, end)
                                if index != centre)
        records.append((time, single(weight * scale), max(0.0, change)))
    return records


def compare(expected, observed, tolerance):
    assert len(expected) == len(observed), (expected, observed)
    errors = [0.0, 0.0, 0.0]
    for left, right in zip(expected, observed, strict=True):
        assert left[0] == right[0], (left, right)
        errors = [max(error, abs(a - b)) for error, a, b in zip(errors, left, right, strict=True)]
    assert max(errors) <= tolerance, errors
    return errors


def fit_commit(probe, records):
    return probe.fit_records(b"".join(pack("<dff", *event) for event in records), [0.75, 1.25, 1.75, 2.25])["commit"]


def replay(probe, pcm, override=None):
    reference = probe.trace(pcm, override)
    assert len(probe.short) == processed_hops(len(pcm)), (len(probe.short), len(pcm))
    coarse, events = select_events(probe.short, probe.long)
    compare(coarse, probe.coarse, 0.0)
    compare(finalize(events, probe.low), reference, 0.0)
    result = {"windows": len(probe.short), "coarse": coarse, "records": reference}
    if override is None:
        short, long, low = pcm_flux(pcm)
        independent_coarse, independent_events = select_events(short, long)
        independent_records = finalize(independent_events, low)
        result["coarse_error"] = compare(independent_coarse, probe.coarse, 0.0001)
        result["record_error"] = compare(independent_records, reference, 0.0001)
        result["grid_commit"] = fit_commit(probe, reference)
        assert fit_commit(probe, independent_records) == result["grid_commit"], result
    return result


def feature_fixtures(probe):
    short = [0.0] * BLOCK_HOPS
    long = [0.0] * ENVELOPE_LENGTH
    long[10] = 8.0
    tie = replay(probe, [0.0] * (len(short) * HOP), (short, long))
    assert not tie["records"], tie

    long[10:13] = [2.0, 7.0, 4.0]
    short[76] = short[85] = 12.0
    complete = replay(probe, [0.0] * (len(short) * HOP), (short, long))
    assert complete["coarse"][0][0] == single(10 * COARSE_TICK), complete
    assert abs(complete["records"][0][0] * RATE - 4224) < 0.002, complete

    short = short[:25 * LONG_HOP]
    partial = replay(probe, [0.0] * (len(short) * HOP + 81), (short, long[:25]))
    assert partial["coarse"] and partial["records"][0][0] == partial["coarse"][0][0], partial

    results = {
        "strict_envelope_tie": tie,
        "first_refinement_tie": complete,
        "unrefined_final_envelope": partial,
    }
    for name, shift, count in (("duplicate_refined_time", -2, 1), ("nearly_equal_refined_time", 0, 2)):
        short = [0.0] * BLOCK_HOPS
        long = [0.0] * ENVELOPE_LENGTH
        short[85 + shift * LONG_HOP] = short[93 + shift * LONG_HOP] = 12.0
        long[11 + shift:17 + shift] = [6.0, 34.0, 2.0, 37.0, 2.2, 38.0]
        result = replay(probe, [0.0] * (len(short) * HOP), (short, long))
        assert len(result["coarse"]) == 2 and len(result["records"]) == count, result
        assert result["records"][0][1] < 1.0, result
        results[name] = result
    return results


def main():
    probe = EventTrace()
    noise = Random(761)
    try:
        impulse_pcm, _ = impulse_train([0.75 + index * 0.5 for index in range(7)])
        pcm_fixtures = {
            "impulses": [value for value, in iter_unpack("<f", impulse_pcm)],
            "regular_kicks": kick_train([0.75 + index * 0.5 for index in range(7)], RATE),
            "irregular_kicks": kick_train([0.22, 0.63, 0.96, 1.83, 2.78, 3.69, 4.62, 4.81], RATE),
            "shaped_noise_with_partial_input_block": [
                noise.uniform(-0.8, 0.8) * (index % 917) / 917 for index in range(429 * HOP + 34)
            ],
        }
        results = {name: replay(probe, list(map(single, pcm))) for name, pcm in pcm_fixtures.items()}
        results.update(feature_fixtures(probe))
        print(json.dumps(results, indent=2))
    finally:
        probe.accelerate.close()


if __name__ == "__main__":
    main()
