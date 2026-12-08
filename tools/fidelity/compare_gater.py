"""Compare Gater control, envelope and noise measurements with TDJ1.

Arguments: archived executable, effect response probe, evidence directory.
"""

from itertools import product
from pathlib import Path
from statistics import mean, pstdev
from struct import iter_unpack, pack
from subprocess import run
from sys import argv

from arm_gater_response import NativeGater, as_float, float_word, get, pair


rate = 44100
scale = 1 << 23
amplitude = scale // 2


def pad_bands(native):
    points = [0, 1]
    for boundary in (0.25, 0.5, 0.75):
        bits = float_word(boundary)
        points.extend(as_float(value) for value in range(bits - 1, bits + 2))
    for x, bpm in product(points, (118, 120, 163)):
        bar = rate * 240 / bpm
        native.start(x, 0.7, bar)
        divisor = (4, 8, 16, 32)[min(3, int(x * 4))]
        assert get(native.effect + 0xE0)[0] == divisor
        period = int(bar) // divisor
        assert pair(*get(native.effect + 0x28, 2)) == period
        assert pair(*get(native.effect + 0x40, 2)) == max(512, int(2 * period / 3))
    return len(points) * 3


def render_case(native, probe, initial_x, duration, events, start=0, anchor=0, sizes=(256,), noise_only=False):
    x, y, bpm, enabled = initial_x, 1, 120, True
    native.start(x, y, rate * 240 / bpm, anchor)
    state, archive = bytearray(), bytearray()
    difference, raw_noise = [], []
    offset, block = 0, 0
    level = 0 if noise_only else amplitude
    while offset < duration:
        if offset in events:
            command, *values = events[offset]
            if command == "pad":
                x, y = values
                native.pad(x, y)
            elif command == "clock":
                bpm, anchor = values
                native.set_clock(rate * 240 / bpm, anchor)
            else:
                enabled, = values
                if enabled:
                    native.pad(x, y)
                native.enable(enabled)
        distance = min((frame - offset for frame in events if frame > offset), default=duration)
        frames = min(sizes[block % len(sizes)], duration - offset, distance)
        position = start + offset
        clock = position - anchor
        state += pack("<IIdddq", frames, enabled, bpm, x, y, clock)
        state += pack("<ii", level, -level) * frames
        left, right = native.render(position, [level] * frames, [-level] * frames)
        for l, r in zip(left, right):
            archive += pack("<ii", l, r)
            difference.append((l - r) / scale)
            if noise_only:
                assert l == r
                raw_noise.append(l / scale)
        offset += frames
        block += 1
    result = run([probe, str(rate), "gater"], input=state, check=True, capture_output=True).stdout
    assert len(result) == len(archive)
    if noise_only:
        candidate_noise = []
        for l, r in iter_unpack("<ff", result):
            assert l == r
            candidate_noise.append(l)
        return state, archive, result, raw_noise, candidate_noise
    candidate = [l - r for l, r in iter_unpack("<ff", result)]
    return state, archive, result, difference, candidate


def measure_gate(native, probe, output):
    cases = []
    for x, start in product((0, 0.25, 0.5, 0.75), (0, 123, 2500)):
        cases.append((f"bands-{x:g}-{start}", x, 32768, {}, {"start": start, "anchor": 100}))
    cases.extend((
        ("late-press", 1, 32768, {}, {"start": 20000, "anchor": 1234}),
        ("slower-early", 1, 32768, {600: ("pad", 0, 1)}, {}),
        ("slower-late", 1, 32768, {3000: ("pad", 0, 1)}, {}),
        ("faster", 0, 32768, {1000: ("pad", 1, 1)}, {}),
        ("amount-and-lift", 1, 32768, {123: ("pad", 1, 0.3), 1200: ("enable", False),
                                     3100: ("enable", True), 9936: ("pad", 0.5, 0.6)},
         {"sizes": (32, 257, 64, 512)}),
        ("tempo-and-grid-origin", 0.75, 80000, {9123: ("clock", 163, 731), 23318: ("clock", 118, -203)},
         {"sizes": (128, 256, 512)}),
        ("settled-rate-moves", 1, 550000, {450713: ("pad", 0.5, 1), 478020: ("pad", 0.25, 1),
                                         490725: ("pad", 0, 1), 520000: ("pad", 1, 1)},
         {"sizes": (512, 1024)}),
    ))
    failures = []
    worst, frames = 0, 0
    for name, x, duration, events, options in cases:
        state, archive, result, reference, candidate = render_case(native, probe, x, duration, events, **options)
        fault, index = max((abs(a - b), index) for index, (a, b) in enumerate(zip(reference, candidate)))
        worst = max(worst, fault)
        frames += len(reference)
        print(f"{name}: {len(reference)} frames, peak envelope difference {fault:.8f}")
        if events:
            for suffix, signal in (("input", state), ("reference", archive), ("candidate", result)):
                (output / f"{name}.{suffix}").write_bytes(signal)
        if fault > 0.000002:
            failures.append(f"{name}: {fault:.8f} at frame {index}")
    print(f"{len(cases)} timing cases, {frames} frames, peak envelope difference {worst:.8f}.")
    return failures


def measure_noise(native, probe, output):
    for x in (0, 0.25, 0.5, 1):
        state, archive, result, reference, candidate = render_case(
            native, probe, x, 65536, {}, sizes=(512,), noise_only=True)
        for suffix, signal in (("input", state), ("reference", archive), ("candidate", result)):
            (output / f"noise-{x:g}.{suffix}").write_bytes(signal)
        # Include the filtered decay and the noise rise at each gate opening.
        means = mean(reference[512:]), mean(candidate[512:])
        deviations = pstdev(reference[512:]), pstdev(candidate[512:])
        print(f"X {x:g} noise mean {means[0]:.6f} -> {means[1]:.6f}, deviation {deviations[0]:.6f} -> {deviations[1]:.6f}")
        assert abs(means[1] / means[0] - 1) < 0.04
        assert abs(deviations[1] / deviations[0] - 1) < 0.08


if __name__ == "__main__":
    probe = str(Path(argv[2]).resolve())
    evidence = Path(argv[3])
    evidence.mkdir(parents=True, exist_ok=True)
    native = NativeGater()
    print(f"{pad_bands(native)} archived pad and clock checks passed.")
    mismatches = measure_gate(native, probe, evidence)
    measure_noise(native, probe, evidence)
    if mismatches:
        raise SystemExit("\n".join(mismatches))
