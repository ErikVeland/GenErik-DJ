"""Replay TDJ1's transient analysis for synthetic mono and stereo PCM."""

import ctypes as C
import json
from math import cos, exp, floor, pi, pow, sin
from random import Random
from struct import iter_unpack, pack, unpack

from arm_hotcue_launch import arm, get, put, regs
from arm_key_lock_accelerate import FLOATS, LENGTH, STRIDE, floats
from arm_magnetic_grid_fit import MagneticFit
from compare_key_lock import float_word, word_float
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP


RATE = 22050


class TransientDetector(MagneticFit):
    def __init__(self):
        super().__init__()
        self.imports.update({
            0x5CFD0C: self.align,
            0x5D01EC: self.allocate,
            0x5D082C: self.cosine,
            0x5D0A8C: self.floor_double,
            0x5D0B4C: self.runtime_noop,
            0x5D106C: lambda base, exponent, *_: float_word(pow(word_float(base), word_float(exponent))),
        })
        arm.hook_add(UC_HOOK_CODE, self.invoke, begin=0x5CFD0C, end=0x5CFD0C)
        dsp = self.accelerate
        for address, name in ((0x5CE57C, "vDSP_vdist"), (0x5CE61C, "vDSP_vsub")):
            fn = getattr(dsp.lib, name)
            fn.argtypes = [FLOATS, STRIDE, FLOATS, STRIDE, FLOATS, STRIDE, LENGTH]
            arm.hook_add(UC_HOOK_CODE, dsp.invoke, lambda args, fn=fn: dsp.binary(fn, args),
                         begin=address, end=address)
        for address, name in ((0x5CE5FC, "vDSP_vsadd"), (0x5CE63C, "vDSP_vthres")):
            fn = getattr(dsp.lib, name)
            fn.argtypes = [FLOATS, STRIDE, FLOATS, FLOATS, STRIDE, LENGTH]
            arm.hook_add(UC_HOOK_CODE, dsp.invoke, lambda args, fn=fn: self.scalar(fn, args),
                         begin=address, end=address)
        for address, name in ((0x5CE4EC, "vDSP_meanv"), (0x5CE4FC, "vDSP_measqv"), (0x5CE53C, "vDSP_sve")):
            fn = getattr(dsp.lib, name)
            fn.argtypes = [FLOATS, STRIDE, FLOATS, LENGTH]
            arm.hook_add(UC_HOOK_CODE, dsp.invoke, lambda args, fn=fn: self.reduce(fn, args),
                         begin=address, end=address)
        dsp.lib.vDSP_mmul.argtypes = [FLOATS, STRIDE, FLOATS, STRIDE, FLOATS, STRIDE, LENGTH, LENGTH, LENGTH]
        arm.hook_add(UC_HOOK_CODE, self.matrix_multiply, begin=0x5CE51C, end=0x5CE51C)
        arm.hook_add(UC_HOOK_CODE, self.shift_window, begin=0x35F640, end=0x35F640)

    @staticmethod
    def align(alignment, length, pointer, capacity):
        address, = get(pointer)
        space, = get(capacity)
        aligned = (address + alignment - 1) & -alignment
        padding = aligned - address
        if length + padding > space:
            return 0
        put(pointer, aligned)
        put(capacity, space - padding)
        return aligned

    @staticmethod
    def cosine(low, high, *_):
        value, = unpack("<d", pack("<II", low, high))
        return unpack("<II", pack("<d", cos(value)))

    @staticmethod
    def floor_double(low, high, *_):
        value, = unpack("<d", pack("<II", low, high))
        return unpack("<II", pack("<d", floor(value)))

    @staticmethod
    def scalar(fn, args):
        source, step, scalar, output, stride, count = args[:6]
        if count:
            samples = floats(output, count, stride)
            fn(floats(source, count, step), step, floats(scalar, 1), samples, stride, count)
            arm.mem_write(output, bytes(samples))

    @staticmethod
    def reduce(fn, args):
        source, step, output, count = args[:4]
        value = C.c_float()
        if count:
            fn(floats(source, count, step), step, C.byref(value), count)
        arm.mem_write(output, bytes(value))

    def matrix_multiply(self, cpu, _address, _size, _data):
        source, step, rhs, rhs_step = (cpu.reg_read(reg) for reg in regs)
        output, stride, rows, columns, kernel = get(cpu.reg_read(UC_ARM_REG_SP), 5)
        samples = floats(output, rows * columns, stride)
        self.accelerate.lib.vDSP_mmul(
            floats(source, rows * kernel, step), step, floats(rhs, kernel * columns, rhs_step), rhs_step,
            samples, stride, rows, columns, kernel,
        )
        arm.mem_write(output, bytes(samples))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def shift_window(self, cpu, _address, _size, _data):
        # Bridge memmove before the conditional ARM call to preserve Thumb state in Unicorn.
        first = cpu.reg_read(regs[0])
        end = cpu.reg_read(regs[2])
        next_window = first + 64 * 4
        assert end >= next_window
        if end > next_window:
            self.copy(first, next_window, end - next_window, 0)
        cpu.reg_write(UC_ARM_REG_PC, 0x35F64F)

    def detect(self, samples, count, block):
        detector = self.allocate(8)
        self.call(0x35F0C0, detector)
        self.call(0x35F188, detector, count, 1, 0, stack_args=(0,))
        source = self.allocate(len(samples))
        arm.mem_write(source, samples)
        for index in range(0, count, block):
            self.call(0x35F424, detector, source + index * 4, min(block, count - index))
        return self.events(detector)

    def detect_stereo(self, samples, count, block):
        analysis = self.allocate(0x120)
        detector = analysis + 8
        self.call(0x35F0C0, detector)
        self.call(0x344350, analysis, 0x13, count, float_word(44100))
        source = self.allocate(len(samples))
        arm.mem_write(source, samples)
        for index in range(0, count, block):
            self.call(0x3443CE, analysis, source + index * 8, min(block, count - index))
        return self.events(detector)

    def events(self, detector):
        self.call(0x35F840, detector)
        vector = arm.reg_read(regs[0])
        first, end, _ = get(vector, 3)
        return bytes(arm.mem_read(first, end - first)) if first < end else b""


def impulse_train(times, amplitude=0.8, seconds=5):
    samples = [0.0] * round(seconds * RATE)
    for time in times:
        samples[round(time * RATE)] = amplitude
    return pack(f"<{len(samples)}f", *samples), len(samples)


def kick_train(times, sample_rate):
    samples = [0.0] * (5 * sample_rate)
    noise = Random(759)
    for time in times:
        base = round(time * sample_rate)
        for frame in range(round(0.17 * sample_rate)):
            elapsed = frame / sample_rate
            phase = 54 * elapsed + 3 * (1 - exp(-elapsed / 0.014))
            body = 0.6 * exp(-elapsed / 0.048) * sin(2 * pi * phase)
            attack = noise.uniform(-0.24, 0.24) * exp(-elapsed / 0.006)
            samples[base + frame] += body + attack
    return samples


def stereo_pcm(samples, left=1, right=1):
    return b"".join(pack("<ff", left * sample, right * sample) for sample in samples)


def validate_kicks(records, times):
    events = list(iter_unpack("<dff", records))
    substantial = [time for time, weight, _ in events if weight >= 0.01]
    assert len(substantial) == len(times), events
    errors = [1000 * (actual - expected) for actual, expected in zip(substantial, times, strict=True)]
    assert max(map(abs, errors)) < 12, (events, errors)
    assert abs(max(weight for _, weight, _ in events) - 1) < 0.000001, events
    for time, _, _ in events:
        hop_index = time * RATE / 128
        assert abs(hop_index - round(hop_index)) < 0.0001, (time, hop_index)
    return events, errors


def main():
    probe = TransientDetector()
    try:
        times = [0.75 + index * 0.5 for index in range(7)]
        pcm, count = impulse_train(times)
        impulses = probe.detect(pcm, count, 4096)
        assert not impulses, list(iter_unpack("<dff", impulses))

        mono = kick_train(times, RATE)
        pcm = pack(f"<{len(mono)}f", *mono)
        direct = probe.detect(pcm, len(mono), 4096)
        assert direct == probe.detect(pcm, len(mono), 997)

        stereo = kick_train(times, 44100)
        interleaved = stereo_pcm(stereo)
        left_only = probe.detect_stereo(stereo_pcm(stereo, right=0), len(stereo), 4096)
        half_level = probe.detect_stereo(stereo_pcm(stereo, left=0.5, right=0.5), len(stereo), 4096)
        assert left_only == half_level
        opposition = probe.detect_stereo(stereo_pcm(stereo, right=-1), len(stereo), 4096)
        assert not opposition, list(iter_unpack("<dff", opposition))

        mono_events, mono_errors = validate_kicks(direct, times)
        guide = times[:4]
        mono_fit = probe.fit_records(direct, guide)
        assert mono_fit["commit"] == {"bpm": 120.46499633789062, "anchor_ticks": 33072}, mono_fit
        stereo_runs = {}
        for block in (4096, 998, 1024, 2048, 8192):
            records = probe.detect_stereo(interleaved, len(stereo), block)
            events, errors = validate_kicks(records, times)
            stereo_runs[block] = {"events": events, "errors_ms": errors, "fit": probe.fit_records(records, guide)}

        reference_events = stereo_runs[4096]["events"]
        reference_times = [time for time, _, _ in reference_events]
        for block, run in stereo_runs.items():
            assert [time for time, _, _ in run["events"]] == reference_times, (block, run)
            assert run["fit"]["commit"] == mono_fit["commit"], (block, run)
            run["max_weight_delta"] = max(
                abs(weight - reference_weight)
                for (_, weight, _), (_, reference_weight, _) in zip(run["events"], reference_events, strict=True)
            )

        print(json.dumps({
            "impulses_mono": list(iter_unpack("<dff", impulses)),
            "kicks_mono": {"events": mono_events, "errors_ms": mono_errors, "fit": mono_fit},
            "identical_mono_block_sizes": [4096, 997],
            "kicks_stereo_by_block_size": stereo_runs,
            "left_only_matches_half_level": True,
            "opposition_events": list(iter_unpack("<dff", opposition)),
        }, indent=2))
    finally:
        probe.accelerate.close()


if __name__ == "__main__":
    main()
