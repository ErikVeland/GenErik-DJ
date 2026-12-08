"""Compare the TDJ1 scratch read and native stereo output on a patterned signal."""

import argparse
from csv import DictReader
import json
from pathlib import Path
from struct import pack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_SP

from arm_hotcue_launch import arm, get, pair, put, regs
from arm_key_lock_cache import CHUNK_FRAMES
from arm_s2mk2_mixer_release import MixerRelease
from arm_s2mk2_release_voice import DECK_HANDLERS, ReleaseTiming
from arm_s2mk2_voice_filter import float32
from arm_scratch_release_cache import from_double, words
from compare_key_lock import ArchiveStretch, word_float


SOURCE_SCALE = 1 << 24
ORIGIN = 35025
CASES = (
    (64, (0.5,) * 8),
    (128, (-0.5,) * 8),
    (128, (0.5, 0.5, -0.5, -0.5, -1, -1, 1, 1, 1, 0, -1, -0.25)),
    (512, (-1.5,) * 5),
)
STARTUP = 384


def patterned_sample(frame):
    return (frame * 412237 + frame * frame * 651023) % 1048576 - 524288


def interpolate(taps, x):
    y0, y1, y2, y3 = taps
    return (
        -y0 * (x - 1) * (x - 2) * (x - 3) / 6
        + y1 * x * (x - 2) * (x - 3) / 2
        - y2 * x * (x - 1) * (x - 3) / 2
        + y3 * x * (x - 1) * (x - 2) / 6
    )


class ScratchRead(MixerRelease):
    def __init__(self, archive):
        super().__init__(archive)
        self.hooks += [
            arm.hook_add(UC_HOOK_CODE, self.check, begin=address, end=address)
            for address in (0x195538, 0x186FB0, 0x195760, 0x1957FA)
        ]

    def fill_pattern(self):
        cache = self.caches[0]
        for slot in range(get(cache + 0x30B94)[0]):
            record = cache + 0x25000 + slot * 0x30
            left, right, chunk = get(record + 8, 3)
            count = get(record + 0x1C)[0]
            start = chunk * CHUNK_FRAMES
            data = pack(f"<{count}i", *(patterned_sample(frame) for frame in range(start, start + count)))
            assert left == right
            arm.mem_write(left, data)

    def check(self, cpu, address, _size, _data):
        if self.renderer != self.outgoing:
            return
        stack = cpu.reg_read(UC_ARM_REG_SP)
        if address == 0x195538:
            self.center = pair(*get(self.outgoing + 0x0C, 2))
            self.phase = word_float(get(self.outgoing + 0x3C)[0])
            self.step = word_float(get(stack + 0x54)[0])
            if self.step < 0 and self.phase > 0:
                self.phase = 0
            self.channel = 0
        elif address == 0x186FB0:
            r0, r1, r2, r3 = (cpu.reg_read(reg) for reg in regs)
            taps = (from_double(r0, r1), from_double(r2, r3),
                    from_double(*get(stack, 2)), from_double(*get(stack + 8, 2)))
            fraction = from_double(*get(stack + 16, 2))
            whole = int(self.phase)
            direction = -1 if self.step < 0 else 1
            first = self.center + direction * abs(whole) - (direction < 0)
            assert fraction == abs(self.phase - whole)
            expected = tuple(patterned_sample(first + n * direction) / SOURCE_SCALE for n in range(4))
            assert expected == taps, (self.center, self.step, self.phase, expected, taps)
            self.pending = interpolate(taps, fraction)
            self.channel += 1
            if self.channel == 2:
                self.phase = float32(self.phase + self.step)
                self.channel = 0
        else:
            actual = from_double(*get(stack + 0x48, 2))
            self.maximum = max(abs(actual - self.pending), self.maximum)
            assert abs(actual - self.pending) < 1e-8
            self.checked += 1

    def run_case(self, block, rates):
        self.prepare_mixer(ReleaseTiming(), False, 300_000, rates[0])
        self.fill_pattern()
        self.checked, self.maximum = 0, 0.0
        assert pair(*get(self.outgoing + 0x0C, 2)) == ORIGIN
        samples = []
        for n, rate in enumerate(rates):
            self.platter_rate = rate
            voice, mixed, _ = self.render(87_000 + n * block, block)
            assert voice == mixed
            samples.extend(voice)
        return dict(block=block, rates=rates, checks=self.checked, max_interpolation_error=self.maximum,
                    samples=samples)



    def run_release(self):
        timing = ReleaseTiming(source_frame=95_000, rate=1)
        self.prepare_mixer(timing, False, 300_000, 0.5)
        self.fill_pattern()
        self.checked, self.maximum = 0, 0.0
        assert pair(*get(self.outgoing + 0x0C, 2)) == ORIGIN
        first = timing.command_frame
        block = 128
        warm = 6
        samples = []
        for n in range(-warm, 0):
            old, _, _ = self.render(first + n * block, block)
            samples.extend(old)
        put(self.mixer + 0x1C20, *words(timing.source_frame))
        put(self.mixer + 0x3C20, *words(first))
        self.dispatch(DECK_HANDLERS[0], 1)
        boundary = pair(*get(self.incoming + 0x190, 2))
        entry = pair(*get(self.incoming + 0x0C, 2))
        assert (boundary - first, entry) == (56, 95_256)
        for chunk in range(entry // CHUNK_FRAMES, entry // CHUNK_FRAMES + 4):
            self.cache_block(0, chunk, 1, 0)
        for frame in range(first, boundary + 512, block):
            old, mixed, _ = self.render(frame, block)
            assert old == mixed
            samples.extend(old)
        return dict(block=block, checks=self.checked, max_interpolation_error=self.maximum,
                    release_frame=warm * block + boundary - first, samples=samples)


def compare_native(cases, path, tolerance):
    with path.open() as capture:
        native = {(int(row["case"]), int(row["streamed"]), int(row["frame"])):
                  tuple(float(row[channel]) for channel in ("left", "right")) for row in DictReader(capture)}
    paired = []
    for case_id, case in enumerate(cases):
        for streamed in (0, 1):
            maximum = 0.0
            startup_maximum = 0.0
            squares = 0.0
            for frame, raw in enumerate(case["samples"]):
                left, right = native.pop((case_id, streamed, frame))
                assert left == right
                error = abs(left - raw / SOURCE_SCALE)
                if frame < STARTUP:
                    startup_maximum = max(startup_maximum, error)
                else:
                    maximum = max(maximum, error)
                    squares += error * error
            count = len(case["samples"]) - STARTUP
            if tolerance is not None:
                assert maximum <= tolerance, (case_id, streamed, maximum)
            paired.append(dict(case=case_id, streamed=streamed, frames=count, max_error=maximum,
                               rms_error=(squares / count) ** 0.5, startup_max_error=startup_maximum))
    assert not native
    return paired


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--host-capture", type=Path)
    parser.add_argument("--sample-tolerance", type=float)
    args = parser.parse_args()
    archive = ArchiveStretch(b"")
    probe = ScratchRead(archive)
    try:
        cases = [probe.run_case(block, rates) for block, rates in CASES]
        cases.append(probe.run_release())
        result = dict(archive=cases)
        if args.host_capture:
            result["native"] = compare_native(cases, args.host_capture, args.sample_tolerance)
        print(json.dumps(result, indent=2))
    finally:
        probe.close()
        archive.accelerate.close()


if __name__ == "__main__":
    main()
