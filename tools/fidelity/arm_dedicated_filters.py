"""Replay the LP Filter and HP Filter effects selected by TDJ1 types 1 and 2."""

from cmath import exp as complex_exp, phase
from itertools import product
from math import cos, exp2, log2, log10, pi, sin
from pathlib import Path
from struct import iter_unpack, pack, unpack
from subprocess import run
from sys import argv

from unicorn import UC_HOOK_CODE

from arm_channel_filter import as_float, float_word
from arm_delay_release import FixedDelay, arm, get, put, stack
from arm_gater_response import NativeGater


class NativeDedicatedFilter(FixedDelay):
    def __init__(self):
        super().__init__()
        for address in (0x5D04CC, 0x5D09EC, 0x5D0E0C):
            arm.hook_add(UC_HOOK_CODE, NativeGater.math, begin=address, end=address)

    def start(self, high_pass, x, y, enabled=True):
        self.allocation = self.heap
        arm.mem_write(self.effect, bytes(0xCC))
        self.call(0x1A8378, self.effect, int(high_pass))
        assert get(self.effect)[0] == 0x7A3010
        self.pad(x, y)
        self.enable(enabled)

    def pad(self, x, y):
        self.call(0x1A8498, self.effect, float_word(x), float_word(y))

    def enable(self, enabled):
        self.call(0x1A8454, self.effect, int(enabled))

    def coefficients(self):
        return unpack("<5i", arm.mem_read(self.effect + 0x7C, 20))

    def render(self, left, right):
        count = len(left)
        arm.mem_write(self.left, pack(f"<{count}i", *left))
        arm.mem_write(self.right, pack(f"<{count}i", *right))
        put(stack, self.right, count, 0)
        self.call(0x1A85C0, self.effect, 0, 0, self.left, count=700 * count + 1000)
        return tuple(
            unpack(f"<{count}i", arm.mem_read(address, count * 4)) for address in (self.left, self.right)
        )


Q24 = 1 << 24


def f32(value):
    return as_float(float_word(value))


def log_range(lower, upper, position):
    start, end = f32(log2(lower)), f32(log2(upper))
    return f32(exp2(f32(start + f32(f32(end - start) * position))))


def expected_coefficients(high_pass, x, y):
    x, y = f32(x), f32(y)
    if high_pass:
        cutoff = 10 if x < 0.01 else log_range(100, 20000, x)
    else:
        cutoff = log_range(20000, 60, f32(1 - f32(1 - x)))
    q = log_range(0.25, 6, y)
    angle = min(cutoff, f32(44100 / 2.01)) * (2 * pi) / 44100
    cosine = cos(angle)
    alpha = sin(angle) / (2 * q)
    edge = (1 + cosine if high_pass else 1 - cosine) / 2
    middle = -2 * edge if high_pass else 2 * edge
    return tuple(int(v / (1 + alpha) * Q24) for v in (edge, middle, edge, 2 * cosine, alpha - 1))


def check_pad(effect):
    # Follow the factory jump table used by the two effect menu IDs.
    for index, expected in enumerate((0x16F6B2, 0x16F926)):
        offset = unpack("<H", arm.mem_read(0x16F678 + 2 * index, 2))[0]
        assert 0x16F678 + 2 * offset == expected

    edge = float_word(0.01)
    positions = (0, 0.005, *map(as_float, (edge - 1, edge, edge + 1)), 0.1, 0.25, 0.5, 0.75, 1)
    checked, maximum = 0, 0
    for high_pass, x, y in product((False, True), positions, (0, 0.4, 0.8, 1)):
        effect.start(high_pass, x, y)
        actual = effect.coefficients()
        expected = expected_coefficients(high_pass, x, y)
        error = max(abs(a - b) for a, b in zip(actual, expected))
        assert error <= 1, (high_pass, x, y, actual, expected)
        checked += 1
        maximum = max(maximum, error)
    print(f"{checked} native coefficient cases, peak difference {maximum} Q24 units")


def pack_block(tape, x, y, enabled, left, right):
    tape.extend(pack("<IIddd", len(left), enabled, 120, x, y))
    interleaved = (sample for pair in zip(left, right) for sample in pair)
    tape.extend(pack(f"<{2 * len(left)}i", *interleaved))


def render_candidate(probe, rate, high_pass, tape):
    command = [probe, str(rate), "hp" if high_pass else "lp"]
    result = run(command, input=tape, check=True, capture_output=True)
    return list(iter_unpack("<2f", result.stdout))


def check_response(effect, probe, evidence):
    settle, measure = 12600, 8820
    count = settle + measure
    bands = (20, 60, 100, 200, 500, 1000, 1400, 3200, 5000, 10000, 16000)
    phases = [[complex_exp(-2j * pi * band * i / 44100) for i in range(count)] for band in bands]
    left = [int(sum(v.real for v in row) * 420000) for row in zip(*phases)]
    right = [int(sum(v.imag for v in row) * 320000) for row in zip(*phases)]
    cases, compared, worst_db, worst_phase = 0, 0, 0, 0
    for high_pass, x, y in product((False, True), (0, 0.01, 0.011, 0.25, 0.5, 0.75, 1), (0, 0.5, 1)):
        effect.start(high_pass, x, y)
        tape, native = bytearray(), []
        for start in range(0, count, 256):
            l, r = left[start:start + 256], right[start:start + 256]
            native.extend(zip(*effect.render(l, r)))
            pack_block(tape, x, y, True, l, r)
        candidate = render_candidate(probe, 44100, high_pass, tape)
        assert len(native) == len(candidate) == count
        native_tail, candidate_tail = native[settle:], candidate[settle:]
        max_db, max_phase = 0, 0
        for signal in phases:
            tail = signal[settle:]
            for channel, level in enumerate((420000, 320000)):
                expected = sum(unit * frame[channel] for unit, frame in zip(tail, native_tail))
                if abs(expected) < level * measure / 2 * 0.00316:
                    continue
                actual = Q24 * sum(unit * frame[channel] for unit, frame in zip(tail, candidate_tail))
                ratio = actual / expected
                max_db = max(max_db, abs(20 * log10(abs(ratio))))
                max_phase = max(max_phase, abs(phase(ratio) * 180 / pi))
                compared += 1
        assert max_db < 0.16 and max_phase < 0.4, (high_pass, x, y, max_db, max_phase)
        cases += 1
        worst_db = max(worst_db, max_db)
        worst_phase = max(worst_phase, max_phase)
        label = "hp" if high_pass else "lp"
        print(f"{label} {x:g} {y:g}: {max_db:.6f} dB, {max_phase:.6f} degrees")
        if evidence and x in (0.011, 1) and y in (0.5, 1):
            with (evidence / f"{label}-{x:g}-{y:g}.s32-f32").open("wb") as file:
                for input_l, input_r, reference, rendered in zip(left, right, native, candidate):
                    file.write(pack("<4i2f", input_l, input_r, *reference, *rendered))
    print(f"{cases} responses and {compared} bands above -50 dB. "
          f"Largest differences {worst_db:.6f} dB and {worst_phase:.6f} degrees.")


def check_native_transitions(effect):
    signal = [round(1048576 * cos(index * 0.58)) for index in range(32)]
    effect.start(True, 0, 0.4)
    pressed, _ = effect.render(signal, signal)
    effect.enable(False)
    released, _ = effect.render(signal, signal)
    energy = sum(dry**2 for dry in signal[16:])
    press_gain = sum(dry * wet for dry, wet in zip(signal[16:], pressed[16:])) / energy
    lift_gain = sum(dry * wet for dry, wet in zip(signal[16:], released[16:])) / energy
    assert press_gain < 0.4 and lift_gain > 1.6
    print(f"Archived short callback gains: press {press_gain:.3f}, lift {lift_gain:.3f}.")

    for high_pass in (False, True):
        effect.start(high_pass, 0, 1)
        peak = 0
        for step in range(64):
            effect.pad(step % 2, 1)
            signal = [round(1048576 * sin(index * 0.3)) for index in range(step * 64, (step + 1) * 64)]
            rendered, _ = effect.render(signal, signal)
            peak = max(peak, max(map(abs, rendered)) / 1048576)
        assert peak > 100, (high_pass, peak)
        print(f"Archived {'HP' if high_pass else 'LP'} endpoint jump: peak {peak:.0f} times the input.")


def check_stability(probe):
    total_cases, total_frames = 0, 0
    largest = 0
    for high_pass, rate, block_size in product((False, True), (8000, 44100, 48000, 96000), (16, 32, 64, 128, 512)):
        tape = bytearray()
        for step in range(256):
            x = step % 2 if step % 8 != 3 else (step % 7) / 6
            y = 1 if step % 8 != 4 else 0
            indices = range(step * block_size, (step + 1) * block_size)
            left = [round(Q24 * 0.126 * sin(index * 0.3)) for index in indices]
            right = [round(Q24 * 0.121 * cos(index * 0.182)) for index in indices]
            pack_block(tape, x, y, step % 13 != 3, left, right)
        rendered = render_candidate(probe, rate, high_pass, tape)
        peak = max(abs(value) for frame in rendered for value in frame)
        assert len(rendered) == block_size * 256 and 0.1 < peak < 1
        total_cases += 1
        total_frames += len(rendered)
        largest = max(largest, peak)
    print(f"{total_cases} motion and release cases, {total_frames} stereo frames, peak {largest:.6f}.")


if __name__ == "__main__":
    evidence = Path(argv[3]) if len(argv) > 3 else None
    if evidence:
        evidence.mkdir(exist_ok=True, parents=True)
    dedicated_filter = NativeDedicatedFilter()
    check_pad(dedicated_filter)
    check_native_transitions(dedicated_filter)
    check_response(dedicated_filter, argv[2], evidence)
    check_stability(argv[2])
