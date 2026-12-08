"""Compare the TDJ1 transient features with an independent FFT."""

import json
from cmath import exp
from math import cos, pi, sin
from random import Random
from struct import pack, unpack

from arm_hotcue_launch import arm, get, regs
from arm_magnetic_grid_fit import single
from arm_transient_detector import TransientDetector
from compare_key_lock import float_word, word_float
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_R4, UC_ARM_REG_SP


WINDOW = 512
HOP = 64
BINS = 256
FLUX_BINS = 80
LONG_HOP = 8


def processed_hops(sample_count):
    return (sample_count // (HOP * LONG_HOP)) * LONG_HOP


def read_floats(address, count):
    return unpack(f"<{count}f", arm.mem_read(address, count * 4))


class SpectralTrace(TransientDetector):
    def __init__(self):
        super().__init__()
        self.frames = []
        self.window = ()
        for address, capture in (
            (0x360A6A, self.capture_window),
            (0x360B0C, self.capture_magnitude),
            (0x360B18, self.capture_compressed),
            (0x360BD6, self.capture_flux),
            (0x360C6E, self.capture_flux),
        ):
            arm.hook_add(UC_HOOK_CODE, capture, begin=address, end=address)

    def capture_window(self, cpu, _address, _size, _data):
        state, vector = (cpu.reg_read(reg) for reg in regs[:2])
        first, end = get(vector, 2)
        assert (end - first) // 4 == WINDOW
        if not self.window:
            coefficients, end = get(state + 0x70, 2)
            assert (end - coefficients) // 4 == WINDOW
            self.window = read_floats(coefficients, WINDOW)
        self.frames.append({"pcm": read_floats(first, WINDOW)})

    def capture_magnitude(self, cpu, _address, _size, _data):
        spectrum, = get(cpu.reg_read(UC_ARM_REG_R4) + 0x7C)
        self.frames[-1]["magnitude"] = read_floats(spectrum, BINS)

    def capture_compressed(self, cpu, _address, _size, _data):
        spectrum, = get(cpu.reg_read(regs[0]) + 0x7C)
        self.frames[-1]["compressed"] = read_floats(spectrum, BINS)

    def capture_flux(self, cpu, address, _size, _data):
        flux, = read_floats(cpu.reg_read(UC_ARM_REG_SP) + 0x10, 1)
        key = "short_flux" if address == 0x360BD6 else "long_flux"
        self.frames[-1][key] = flux

    def trace(self, pcm, block):
        self.frames = []
        self.window = ()
        self.detect(pack(f"<{len(pcm)}f", *pcm), len(pcm), block)
        return self.frames


def half_hann():
    step = single(single(2 * pi) / (WINDOW - 1))
    return [single(0.25 * (1 - cos(single(index * step)))) for index in range(WINDOW)]


def fft_plan():
    width = WINDOW.bit_length() - 1
    reverse = [int(f"{index:0{width}b}"[::-1], 2) for index in range(WINDOW)]
    roots = [exp(-2j * pi * index / WINDOW) for index in range(WINDOW // 2)]
    return reverse, roots


def spectrum(pcm, window, plan):
    reverse, roots = plan
    values = [single(pcm[index] * window[index]) for index in reverse]
    for shift in range(WINDOW.bit_length() - 1):
        half = 1 << shift
        step = WINDOW // (2 * half)
        for start in range(0, WINDOW, 2 * half):
            for offset in range(half):
                left = start + offset
                right = left + half
                rotated = values[right] * roots[offset * step]
                values[left], values[right] = values[left] + rotated, values[left] - rotated
    return [single(2 * abs(value)) for value in values[:BINS]]


def compressed_magnitude(value):
    bits = float_word(single(1 + value))
    exponent = (bits >> 23) - 127
    fraction = single(word_float((bits & 0x007FFFFF) | 0x3F800000) - 1)
    slope = single(single(1.34625) - single(fraction * single(0.346247)))
    approximate_log2 = single(exponent + single(fraction * slope))
    return single(single(0.30103) * approximate_log2)


def positive_flux(current, previous):
    return sum(max(0, single(left - right)) for left, right in zip(current, previous, strict=True))


def validate(probe, pcm, block):
    frames = probe.trace(pcm, block)
    window = half_hann()
    assert len(frames) == processed_hops(len(pcm)), (len(frames), len(pcm))
    assert max(abs(left - right) for left, right in zip(window, probe.window, strict=True)) < 1e-7
    settings = fft_plan()
    padded = [0.0] * (WINDOW - HOP) + pcm
    previous_short = previous_long = [0.0] * FLUX_BINS
    errors = dict.fromkeys(("magnitude", "compressed", "short_flux", "long_flux"), 0.0)
    for index, frame in enumerate(frames):
        start = index * HOP
        expected_pcm = padded[start:start + WINDOW]
        assert list(frame["pcm"]) == expected_pcm, index
        magnitudes = spectrum(expected_pcm, window, settings)
        compressed = list(map(compressed_magnitude, magnitudes))
        for name, expected in (("magnitude", magnitudes), ("compressed", compressed)):
            error = max(abs(left - right) for left, right in zip(expected, frame[name], strict=True))
            errors[name] = max(errors[name], error)
        selected = compressed[:FLUX_BINS]
        short = positive_flux(selected, previous_short)
        errors["short_flux"] = max(errors["short_flux"], abs(short - frame["short_flux"]))
        previous_short = selected
        assert ("long_flux" in frame) == (index % LONG_HOP == 0), index
        if "long_flux" in frame:
            long = positive_flux(selected, previous_long)
            errors["long_flux"] = max(errors["long_flux"], abs(long - frame["long_flux"]))
            previous_long = selected
    assert errors["magnitude"] < 0.00005, errors
    assert errors["compressed"] < 0.00002, errors
    assert max(errors["short_flux"], errors["long_flux"]) < 0.0001, errors
    return {"frames": len(frames), "max_error": errors}


def main():
    noise = Random(760)
    probe = SpectralTrace()
    try:
        fixtures = {
            "silence": ([0.0] * 1024, 997),
            "tones_and_partial_input_block": ([
                0.1 + 0.4 * cos(2 * pi * index / 64) + 0.12 * sin(2 * pi * index * 79 / WINDOW)
                + 0.13 * sin(2 * pi * index * 80 / WINDOW) + 0.15 * (-1) ** index
                for index in range(2048 + 333)
            ], 998),
            "shaped_noise_across_feature_flush": ([
                noise.uniform(-0.6, 0.6) * (index % 637) / 637 for index in range(384 * HOP)
            ], 4096),
        }
        results = {name: validate(probe, list(map(single, pcm)), block) for name, (pcm, block) in fixtures.items()}
        print(json.dumps(results, indent=2))
    finally:
        probe.accelerate.close()


if __name__ == "__main__":
    main()
