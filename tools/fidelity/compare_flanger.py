"""Compare the compiled Flanger with the archive at 44.1 kHz.

Arguments: archived TDJ1 executable, probe executable, evidence directory.
"""

from itertools import chain, product
from math import sqrt
from pathlib import Path
from random import Random
from struct import iter_unpack, pack, unpack
from subprocess import run
from sys import argv

from arm_flanger_response import NativeFlanger, amplitude, arm


def source(rng, frames, channel, position):
    if channel == "stereo":
        return [(rng.randrange(-amplitude // 16, amplitude // 16),
                 rng.randrange(-amplitude // 16, amplitude // 16)) for _ in range(frames)]
    if channel == "right":
        return [(0, amplitude // 4)] * frames
    return [(amplitude // 2, 0) if (position + index) % 277 == 0 else (0, 0) for index in range(frames)]


def gain_slew(level, target, frames):
    if level == target:
        return [32768 if target >= 32640 else target] * frames, target
    start, end = level >> 7, target >> 7
    direction = 1 if end > start else -1
    steps = abs(end - start)
    gains = [(start + min(frame, steps) * direction) << 7 for frame in range(frames)]
    remaining = target if frames >= steps else (start + frames * direction) << 7
    return gains, remaining


def replay(fx, index, sizes, channel):
    random = Random(727)
    x, y, bpm = (index + 0.5) / 11, (0.3, 0.6, 1)[index % 3], 120
    fx.start(x, y, 88200)
    enabled = True
    reference, expected, inputs = bytearray(), bytearray(), bytearray()
    position = 0
    continuous_dry = None
    for block in range(72):
        if block == 16:
            x, y = 1, 1 if channel == "right" else 0.77
            fx.pad(x, y)
        if block == 26:
            bpm = 160
            fx.set_period(66150)
        if block == 36:
            enabled = False
            fx.enable(enabled)
        if block == 48:
            enabled = True
            x, y = 0.95, 0.6
            fx.pad(x, y)
            fx.enable(enabled)
        if block == 64:
            y = 0
            fx.pad(x, y)
        frames = sizes[block % len(sizes)]
        signal = source(random, frames, channel, position)
        position += frames
        inputs += pack("<IIddd", frames, enabled, bpm, x, y)
        inputs += pack(f"<{2 * frames}i", *chain.from_iterable(signal))
        dry, dry_target, _, wet = unpack("<4H", arm.mem_read(fx.effect + 0x118, 8))
        left, right = fx.render(*zip(*signal))
        reference += pack(f"<{2 * frames}i", *chain.from_iterable(zip(left, right)))
        bypassed = not enabled and wet == 0
        if continuous_dry is None and bypassed and dry < 32767:
            continuous_dry = dry
        if continuous_dry is None:
            expected += reference[-8 * frames:]
            continue
        gains, continuous_dry = gain_slew(continuous_dry, dry_target, frames)
        archived = [32768] * frames if bypassed else gain_slew(dry, dry_target, frames)[0]
        for sample, rendered_l, rendered_r, gain, native in zip(signal, left, right, gains, archived):
            delta_l, delta_r = [(value * gain >> 15) - (value * native >> 15) for value in sample]
            expected += pack("<2i", rendered_l + delta_l, rendered_r + delta_r)
        if continuous_dry == unpack("<H", arm.mem_read(fx.effect + 0x118, 2))[0]:
            continuous_dry = None
    return inputs, reference, expected


if __name__ == "__main__":
    probe = str(Path(argv[2]).resolve())
    output = Path(argv[3])
    output.mkdir(parents=True, exist_ok=True)
    fx = NativeFlanger()
    samples = 0
    worst = 0
    sum_squares = 0
    corrected_samples, raw_peak = 0, 0
    failures = []
    configs = (((64,), "left"), ((64,), "right"), ((128,), "right"), ((32, 128, 257, 17, 64), "stereo"))
    for index, (sizes, channel) in product(range(11), configs):
        inputs, reference, expected = replay(fx, index, sizes, channel)
        result = run([probe], input=inputs, capture_output=True, check=True).stdout
        case = output / f"{index}-{channel}-{sizes[0]}"
        case.with_suffix(".input").write_bytes(inputs)
        case.with_suffix(".reference").write_bytes(reference)
        case.with_suffix(".expected").write_bytes(expected)
        case.with_suffix(".candidate").write_bytes(result)
        assert len(result) == len(reference)
        pairs = zip(iter_unpack("<i", expected), iter_unpack("<f", result))
        differences = [abs(a / amplitude - b) for (a,), (b,) in pairs]
        raw = zip(iter_unpack("<i", reference), iter_unpack("<i", expected))
        safety_differences = [abs(a - b) / amplitude for (a,), (b,) in raw]
        corrected_samples += sum(difference != 0 for difference in safety_differences)
        raw_peak = max(raw_peak, max(safety_differences))
        sample, error = max(enumerate(differences), key=lambda item: item[1])
        worst = max(worst, error)
        sum_squares += sum(difference * difference for difference in differences)
        samples += len(differences)
        if error > 0.00004:
            failures.append(f"{case.name}: {error:.8f} at stereo sample {sample}")
    rms = sqrt(sum_squares / samples)
    print(f"Compared {samples} samples at 44.1 kHz. Peak error {worst:.8f}. RMS error {rms:.8f}.")
    print(f"The dry fade extends over {corrected_samples} affected samples. Peak dry correction {raw_peak:.8f}.")
    if failures:
        raise SystemExit("\n".join(failures))
