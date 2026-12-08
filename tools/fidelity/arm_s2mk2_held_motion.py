"""Verify the archived S2 MK2 renderer's held rate and near-zero gain."""

import argparse
from csv import DictReader
import json
from pathlib import Path
from struct import unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_SP

from arm_hotcue_launch import arm, get, pair, put, regs
from arm_s2mk2_mixer_release import MixerRelease, WRITE_CLOCK_INPUT
from arm_s2mk2_release_voice import ReleaseTiming
from arm_s2mk2_voice_filter import float32
from compare_key_lock import ArchiveStretch, float_word, word_float


CORRECT_RATE = 0x195512
CORRECTION_READY = 0x195516
READ_AVERAGE = 0x195518
AVERAGE_READY = 0x195526
GATE_LEFT = 0x195132
GATE_LEFT_DONE = 0x195136
GATE_RIGHT = 0x195148
GATE_RIGHT_DONE = 0x19514C
GAIN_ONE = 32767
RATE_WINDOW = 10
CORRECTION_WINDOW = 22
COUNT_SCALE = word_float(0x3FCE3175)


def average(values):
    total = 0.0
    for value in values:
        total = float32(total + value)
    return float32(total / len(values))


def gain_samples(inputs, previous, target):
    if previous == target == GAIN_ONE:
        return inputs
    increment = int((target - previous) / len(inputs))
    return tuple(value * (previous + n * increment) // 32768 for n, value in enumerate(inputs))


def samples(buffer, count):
    return unpack(f"<{count}i", arm.mem_read(buffer, count * 4))


class HeldMotion(MixerRelease):
    def __init__(self, archive):
        super().__init__(archive)
        self.hooks += [
            arm.hook_add(UC_HOOK_CODE, self.check, begin=address, end=address)
            for address in (
                CORRECT_RATE, CORRECTION_READY, READ_AVERAGE, AVERAGE_READY,
                GATE_LEFT, GATE_LEFT_DONE, GATE_RIGHT, GATE_RIGHT_DONE,
            )
        ]

    def mixer_bridge(self, cpu, address, size, data):
        super().mixer_bridge(cpu, address, size, data)
        if address == WRITE_CLOCK_INPUT:
            put(self.route + 0x9C, float_word(self.counts))

    def check(self, cpu, address, _size, _data):
        if self.renderer != self.outgoing:
            return
        r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
        sp = cpu.reg_read(UC_ARM_REG_SP)
        if address == CORRECT_RATE:
            period, count, total, offset = get(r0, 4)
            reference_rate, raw = (word_float(get(ptr)[0]) for ptr in (r1, r2))
            assert raw == float32(self.platter_rate)
            assert reference_rate == float32(self.reference / COUNT_SCALE), (reference_rate, self.reference, raw)
            assert (period, count) == (CORRECTION_WINDOW, self.correction_count)
            assert (word_float(total), word_float(offset)) == (self.error_total, self.correction)
            self.error_total = float32(self.error_total + float32(reference_rate - raw))
            self.correction_count += 1
            if self.correction_count == CORRECTION_WINDOW:
                self.correction = float32(self.error_total / CORRECTION_WINDOW)
                self.correction_count, self.error_total = 0, 0.0
            self.corrected = float32(raw + self.correction)
        elif address == CORRECTION_READY:
            assert word_float(r0) == self.corrected
        elif address == READ_AVERAGE:
            size, filled, values = get(self.outgoing + 0x4CC, 3)
            rate = word_float(get(sp + 0x54)[0])
            assert rate == self.corrected
            assert size == RATE_WINDOW and filled == len(self.history)
            assert list(map(word_float, get(values, filled))) == self.history
            self.history = [rate, *self.history[:RATE_WINDOW - 1]]
            self.segment = dict(corrected_rate=rate, read_rate=average(self.history),
                                rate_correction=self.correction, start_gain=self.gain)
        elif address == AVERAGE_READY:
            assert word_float(r0) == self.segment["read_rate"], (word_float(r0), self.segment)
        elif address in (GATE_LEFT, GATE_RIGHT):
            count = pair(r1, r2)
            target = get(sp)[0]
            assert target == (0 if abs(float32(self.platter_rate)) < 0.03 else GAIN_ONE)
            assert r3 == self.segment["start_gain"]
            self.segment.update(count=count, end_gain=target)
            self.pending = r0, count, gain_samples(samples(r0, count), r3, target)
        else:
            buffer, count, expected = self.pending
            actual = samples(buffer, count)
            assert actual == expected, (address, self.segment, actual[:8], expected[:8])
            self.checked_samples += count
            if address == GATE_RIGHT_DONE:
                self.gain = self.segment["end_gain"]
                self.segments_checked.append(self.segment)

    def measure_held(self, block, rates, with_counts):
        self.prepare_mixer(ReleaseTiming(), False, 300_000, rates[0])
        self.history, self.gain = [], 0
        self.correction_count, self.error_total, self.correction = 0, 0.0, 0.0
        self.checked_samples = 0
        output = []
        origin = pair(*get(self.outgoing + 0xC, 2))
        projected = 0.0
        for index, rate in enumerate(rates):
            self.platter_rate = rate
            counts = int(rate * 4) if with_counts and index % 2 else 0
            self.counts, self.reference = counts, float32(counts * 128 / block)
            self.segments_checked = []
            self.render(87_000 + index * block, block)
            assert sum(segment["count"] for segment in self.segments_checked) == block
            cursor = pair(*get(self.outgoing + 0xC, 2))
            projected += sum(segment["read_rate"] * segment["count"] for segment in self.segments_checked
                             if abs(segment["read_rate"]) * segment["count"] >= 0.5)
            output.append(dict(command_rate=rate, counts=counts, cursor=cursor - origin, projected_cursor=projected,
                               segments=self.segments_checked))
        assert all(abs(row["cursor"] - row["projected_cursor"]) < 3 for row in output)
        assert any(callback["command_rate"] * segment["read_rate"] < 0
                   for callback in output for segment in callback["segments"])
        return dict(block=block, with_counts=with_counts, stereo_gain_samples=self.checked_samples, callbacks=output)


def compare_host(results, path, tolerance):
    with path.open() as capture:
        rows = list(DictReader(capture))
    host = {(int(row["block"]), bool(int(row.get("with_counts", 0))),
             bool(int(row.get("streamed", 0))), int(row["index"])): row for row in rows}
    assert len(host) == len(rows)
    paired = []
    for case in results:
        block, with_counts = case["block"], case["with_counts"]
        for streamed in (False, True):
            if (block, with_counts, streamed, 0) not in host:
                continue
            errors = []
            for index, callback in enumerate(case["callbacks"]):
                row = host.pop((block, with_counts, streamed, index))
                assert float(row["rate"]) == callback["command_rate"]
                assert int(row.get("counts", 0)) == callback["counts"]
                errors.append(float(row["cursor"]) - callback["cursor"])
            maximum = max(map(abs, errors))
            if tolerance is not None:
                assert maximum <= tolerance, (block, with_counts, streamed, maximum)
            paired.append(dict(block=block, with_counts=with_counts, streamed=streamed,
                               error_frames=errors, max_error=maximum))
    assert not host
    return paired


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--host-capture", type=Path)
    parser.add_argument("--cursor-tolerance", type=float)
    args = parser.parse_args()
    archive = ArchiveStretch(b"")
    replay = HeldMotion(archive)
    try:
        excursions = (0.5, 0.5, 1, 2, 0.029, 0.031, 0, -0.5, 1, -1, -2, -0.03, -0.031, 1)
        rates = excursions + (0,) * 12 + (0.5, -0.5, -0.75, 0.75, 1)
        results = [replay.measure_held(block, rates, with_counts)
                   for block in (64, 96, 128, 256, 512) for with_counts in (False, True)]
        report = dict(archive=results)
        if args.host_capture:
            report["native_comparisons"] = compare_host(results, args.host_capture, args.cursor_tolerance)
        print(json.dumps(report, indent=2))
    finally:
        replay.close()
        archive.accelerate.close()


if __name__ == "__main__":
    main()
