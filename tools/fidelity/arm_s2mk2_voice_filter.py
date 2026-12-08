"""Compare TDJ1's scratch low-pass coefficient writer with its numeric model."""

import argparse
from itertools import product
import json
from math import cos, exp2, log, pi, sin
from pathlib import Path
from struct import pack, unpack

from unicorn import UC_HOOK_CODE

from arm_hotcue_launch import arm, get, put, regs
from arm_s2mk2_mixer_release import MixerRelease
from arm_s2mk2_release_voice import ReleaseTiming
from compare_key_lock import ArchiveStretch, float_word, word_float


LOW_PASS_COEFFICIENTS = 0x190F88
COEFFICIENT_SCALE = 1 << 24


def float32(value):
    return unpack("<f", pack("<f", value))[0]


def cutoff_at_speed(speed):
    low, high = (float32(log(f) / log(2)) for f in (20, 20_000))
    return float32(exp2(float32(low + float32(float32(speed) * float32(high - low)))))


def low_pass(speed, previous):
    cutoff = cutoff_at_speed(speed)
    if previous is not None:
        cutoff = max(previous * 0.5, min(previous * 2, cutoff))
    angle = 2 * pi * cutoff / 44100
    if cutoff > 21940.29850746269:
        angle = 3.125962885079467
    c, s = cos(angle), sin(angle)
    a0 = 1 + s
    terms = ((1 - c) * 0.5, 1 - c, (1 - c) * 0.5, -2 * c, 1 - s)
    return cutoff, [int(value / a0 * COEFFICIENT_SCALE) for value in terms]


def compare(archive, state, speed, previous):
    cutoff, coefficients = low_pass(speed, previous)
    archive.call(LOW_PASS_COEFFICIENTS, state, 1, float_word(speed), 0)
    actual_cutoff = word_float(get(state + 0x24)[0])
    actual = list(unpack("<5i", arm.mem_read(state, 20)))
    assert actual_cutoff == cutoff and actual == coefficients, (speed, previous, actual, coefficients)
    return dict(speed=speed, previous=previous, cutoff=cutoff, coefficients=actual)


class MixerFilterTrace(MixerRelease):
    def __init__(self, archive):
        super().__init__(archive)
        self.outgoing = None
        self.renderer = None
        self.hooks += [arm.hook_add(UC_HOOK_CODE, self.trace_filter, begin=at, end=at)
                       for at in (LOW_PASS_COEFFICIENTS, 0x195054, 0x195062)]
        self.pending = None
        self.updates = []

    def trace_filter(self, cpu, address, _size, _data):
        if address == LOW_PASS_COEFFICIENTS and self.outgoing is not None and self.renderer == self.outgoing:
            state, mode, speed, resonance = (cpu.reg_read(reg) for reg in regs)
            assert mode == 1 and resonance == 0
            previous = word_float(get(state + 0x24)[0]) if arm.mem_read(state + 0x28, 1)[0] else None
            filter_input = word_float(speed)
            assert filter_input == float32(max(0.2, min(1, abs(self.platter_rate))))
            self.pending = state, filter_input, previous
        elif address != LOW_PASS_COEFFICIENTS and self.pending is not None:
            state, speed, previous = self.pending
            cutoff, expected = low_pass(speed, previous)
            actual = list(unpack("<5i", arm.mem_read(state, 20)))
            assert cutoff == word_float(get(state + 0x24)[0]) and actual == expected, (speed, previous, actual, expected)
            self.updates.append(dict(platter_rate=self.platter_rate, filter_input=speed,
                                     previous=previous, cutoff=cutoff, coefficients=actual))
            self.pending = None

    def sweep(self, block):
        self.prepare_mixer(ReleaseTiming(), False, 300_000, 0.5)
        self.updates = []
        frame = 87_000
        for rate in (0.5, 0.5, 0.5, 0.85, 0.85, 0.85, -0.85, -0.5, -0.25, 0, 0.1, 0.25, 0.85, 1, 2, -2):
            self.platter_rate = rate
            self.render(frame, block)
            frame += block
        assert self.updates
        return dict(block=block, updates=self.updates)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.parse_args()
    archive = ArchiveStretch(b"")
    replay = MixerFilterTrace(archive)
    try:
        state = archive.allocate(64)
        independent = []
        for speed, previous in product((0, 0.01, 0.125, 0.25, 0.5, 0.62, 0.85, 0.99, 1),
                                       (None, 20, 112, 632, 5000, 20000, 60000)):
            arm.mem_write(state, bytes(64))
            if previous is not None:
                put(state + 0x24, float_word(previous), 1)
            independent.append(compare(archive, state, speed, previous))
        sweeps = []
        for speeds in ((0.25, 1, 1, 1, 1, 1, 0.25, 0.25, 0.25, 0.25, 0.25),
                       (1, 0, 0, 0, 0, 0, 0.5, 0.5, 0.5, 0.85, 0.2)):
            arm.mem_write(state, bytes(64))
            previous = None
            history = []
            for speed in speeds:
                row = compare(archive, state, speed, previous)
                history.append(row)
                previous = row["cutoff"]
            sweeps.append(history)
        mixer_sweeps = [replay.sweep(block) for block in (64, 128, 256)]
        print(json.dumps(dict(independent=independent, sweeps=sweeps, mixer_sweeps=mixer_sweeps), indent=2))
    finally:
        replay.close()
        archive.accelerate.close()


if __name__ == "__main__":
    main()
