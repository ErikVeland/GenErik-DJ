"""Compare stereo preparation and magnetic grid commits with TDJ1."""

from argparse import ArgumentParser
from collections import deque
from hashlib import sha256
import json
from pathlib import Path
from random import Random
from struct import iter_unpack, pack, unpack

from arm_hotcue_launch import arm, regs
from arm_magnetic_grid_fit import single
from arm_transient_detector import kick_train
from arm_transient_events import EventTrace, compare, finalize, pcm_flux, select_events
from unicorn import UC_HOOK_CODE


COEFFICIENTS = (
    -0.00040742289274930954, 0.0023134213406592607, -0.0076508717611432076, 0.01953672058880329,
    -0.042913053184747696, 0.08759521692991257, -0.18585224449634552, 0.627376139163971,
)
TAPS = tuple(COEFFICIENTS[index] for index in (2, 1, 0, 3, 6, 5, 4, 7, 5, 6, 7, 4, 1, 2, 3, 0))
PCM_SCALE = single(1 / 32767)
READER_BLOCK = 8192


class HalfRateFilter:
    def __init__(self):
        self.delay = deque([0.0] * 8)
        self.history = [0.0] * len(TAPS)
        self.even_first = True

    def process(self, mono):
        count = len(mono) // 2
        if count == 0:
            return []
        output = [] if self.even_first else [0.0]
        pending = 0.0
        for index, value in enumerate(mono):
            if bool(index % 2) == self.even_first:
                self.history = [single(total + single(tap * value))
                                for total, tap in zip(self.history, TAPS, strict=True)]
                pending = self.history.pop(0)
                self.history.append(0.0)
            else:
                delayed = self.delay.popleft()
                self.delay.append(value)
                if len(output) < count:
                    output.append(single(0.5 * single(delayed + pending)))
        self.even_first = self.even_first and len(mono) % 2 == 0
        return output


class StereoTrace(EventTrace):
    def __init__(self):
        super().__init__()
        self.mono = bytearray()
        arm.hook_add(UC_HOOK_CODE, self.capture_prepared, begin=0x35F424, end=0x35F424)

    def capture_prepared(self, cpu, _address, _size, _data):
        source = cpu.reg_read(regs[1])
        count = cpu.reg_read(regs[2])
        if count:
            self.mono.extend(cpu.mem_read(source, count * 4))

    def trace_stereo(self, data, sizes):
        self.short.clear()
        self.long.clear()
        self.low.clear()
        self.coarse.clear()
        self.mono.clear()
        loader = self.allocate(0x140)
        detector = loader + 0x18
        self.call(0x35F0C0, detector)
        self.call(0x173B08, loader, len(data) // 4, 0)
        source = self.allocate(len(data))
        arm.mem_write(source, data)
        offset = 0
        for count in sizes:
            self.call(0x173B2A, loader, source + 4 * offset, count)
            offset += count
        assert 4 * offset == len(data), (offset, len(data))
        return list(iter_unpack("<dff", self.events(detector)))


def independent_stereo(data, sizes):
    filter_state = HalfRateFilter()
    prepared = []
    offset = 0
    for count in sizes:
        mono = []
        for left, right in iter_unpack("<hh", data[offset:offset + count * 4]):
            channel_sum = single(single(left * PCM_SCALE) + single(right * PCM_SCALE))
            mono.append(single(0.5 * channel_sum))
        prepared.extend(filter_state.process(mono))
        offset += 4 * count
    return prepared


def compare_boundary_cases(probe):
    rng = Random(762)
    checked = 0
    partitions = [(64,), (16, 48), (15, 49), (15, 15, 34), (18, 1, 45), (1, 63), (2,) * 32, (0, 64)]
    for _ in range(128):
        cuts = sorted(rng.sample(range(1, 64), rng.randrange(1, 10)))
        partitions.append(tuple(right - left for left, right in zip([0] + cuts, cuts + [64], strict=True)))
    values = [single(rng.uniform(-0.9, 0.9)) for _ in range(64)]
    source = probe.allocate(64 * 4)
    output = probe.allocate(32 * 4)
    arm.mem_write(source, pack("<64f", *values))
    for sizes in partitions:
        state = probe.allocate(0xD0)
        probe.call(0x348056, state)
        independent = HalfRateFilter()
        start = 0
        for count in sizes:
            expected = independent.process(values[start:start + count])
            probe.call(0x348080, state, source + start * 4, output, count)
            assert bytes(arm.mem_read(output, 4 * len(expected))) == pack(f"<{len(expected)}f", *expected), sizes
            start += count
            checked += len(expected)
    return {"partitions": len(partitions), "bit_identical_samples": checked}


def block_sizes(frame_count, block):
    return [min(block, frame_count - offset) for offset in range(0, frame_count, block)]


def compare_stereo(probe, data, block):
    assert data and len(data) % 4 == 0
    sizes = block_sizes(len(data) // 4, block)
    reference = probe.trace_stereo(data, sizes)
    mono = independent_stereo(data, sizes)
    packed = pack(f"<{len(mono)}f", *mono)
    assert packed == probe.mono, (len(packed), len(probe.mono), block)
    derived_coarse, derived_events = select_events(probe.short, probe.long)
    compare(derived_coarse, probe.coarse, 0.0)
    compare(finalize(derived_events, probe.low), reference, 0.0)

    short, long, low = pcm_flux(mono)
    coarse, events = select_events(short, long)
    fitted_records = finalize(events, low)
    coarse_error = compare(coarse, probe.coarse, 0.0001)
    record_error = compare(fitted_records, reference, 0.0001)
    guide = [0.75, 1.25, 1.75, 2.25]
    expected_fit = probe.fit_records(b"".join(pack("<dff", *event) for event in reference), guide)["commit"]
    actual_fit = probe.fit_records(b"".join(pack("<dff", *event) for event in fitted_records), guide)["commit"]
    assert actual_fit == expected_fit, (actual_fit, expected_fit)
    return {
        "input_sha256": sha256(data).hexdigest(),
        "block_frames": block,
        "prepared_frames": len(mono),
        "prepared_sha256": sha256(packed).hexdigest(),
        "coarse_error": coarse_error,
        "record_error": record_error,
        "records": reference,
        "grid_commit": expected_fit,
    }


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--pcm", action="append", type=Path, default=[], help="44.1 kHz stereo signed 16-bit PCM excerpt")
    args = parser.parse_args()
    probe = StereoTrace()
    try:
        samples = kick_train([0.75 + index * 0.5 for index in range(7)], 44100)
        stereo = b"".join(pack("<hh", round(sample * 30000), round(sample * 21000)) for sample in samples)
        results = {"filter_boundaries": compare_boundary_cases(probe)}
        results["synthetic"] = [compare_stereo(probe, stereo, block) for block in (READER_BLOCK, 4096, 998, 997)]
        results["music_excerpts"] = [compare_stereo(probe, path.read_bytes(), READER_BLOCK) for path in args.pcm]
        print(json.dumps(results, indent=2))
    finally:
        probe.accelerate.close()


if __name__ == "__main__":
    main()
