"""Compare Reverse Grain capture, grain overlap and lift against TDJ1."""

from itertools import product
from math import isfinite
from pathlib import Path
from statistics import mean, median
from struct import iter_unpack, pack
from subprocess import run
from sys import argv

from arm_grain_effects import NativeGrainEffect, get, render_tagged

Q24 = 1 << 24


def blocks(start, end, length):
    return ((pos, min(length, end - pos)) for pos in range(start, end, length))


def check_windows(effect, probe):
    cases = [(bar, press) for bar in (22050, 32768, 88200)
             for press in (0, bar // 2, bar * 3 // 4)]
    cases += [(32768, 32768 + wait) for wait in (0, 512, 1024, 2048, 4096, 8192, 16384, 32768)]
    controls, expected = bytearray(), []
    for bar, press in cases:
        effect.start(True, 0.5, 1, bar, False)
        for pos, count in blocks(0, press, 1024):
            render_tagged(effect, pos, count)
        effect.pad(0.5, 1)
        effect.enable(True)
        for pos, count in blocks(press, max(bar, press) + 512, 1024):
            render_tagged(effect, pos, count)
        capture_end = get(effect.effect + 0x124)[0]
        window = get(effect.effect + 0x12C)[0]
        controls.extend(pack("<2I", capture_end, bar // 4))
        expected.append(window)
    actual = run([probe, "44100", "reverse-windows"], input=controls, capture_output=True, check=True)
    windows = [value for value, in iter_unpack("<I", actual.stdout)]
    assert len(windows) == len(expected)
    assert windows == expected, list(zip(cases, expected, windows))
    print(f"{len(cases)} archived repeat windows matched exactly.")


def paired(effect, probe, bar, x, y, block_size, evidence):
    press, lift, end = bar // 3, bar + 8192, bar + 10240
    effect.start(True, x, y, bar, False)
    bpm = 44100 * 240 / bar
    native, source, tape = [], [], bytearray()
    on = False
    for begin, stop in ((0, press), (press, bar), (bar, lift), (lift, end)):
        if begin in (press, lift):
            on = begin == press
            if on:
                effect.pad(x, y)
            effect.enable(on)
        for pos, count in blocks(begin, stop, block_size):
            left = [16 * (index + 1) for index in range(pos, pos + count)]
            # Label audio after the press separately from the preceding and live audio.
            level = 1048576 if press <= pos < bar else 2097152
            right = [level] * count
            native.extend(zip(*effect.render(pos, left, right)))
            source.extend(zip(left, right))
            tape.extend(pack("<IIddd", count, on, bpm, x, y))
            tape.extend(pack(f"<{count * 2}i", *(v for pair in zip(left, right) for v in pair)))
    result = run([probe, "44100", "reverse"], input=tape, capture_output=True, check=True)
    candidate = list(iter_unpack("<2f", result.stdout))
    assert len(native) == len(candidate) == len(source) == end
    assert all(isfinite(v) and abs(v) < 1 for pair in candidate for v in pair)

    capture_end = (bar // 4) * 4 - 1
    measure = bar + 1536
    expected_level = 2097152 * (1 - y) + 1048576 * y
    assert abs(candidate[measure][1] * Q24 - expected_level) <= 2
    for start, stop in ((0, capture_end), (lift + 256, end)):
        assert all(a == (l / Q24, r / Q24) for a, (l, r) in zip(candidate[start:stop], source[start:stop]))
    assert native[-1] == source[-1]
    assert abs(native[bar + 7168][1] - expected_level) < 256
    assert max(frame[1] for frame in candidate) <= 2097152 / Q24
    if block_size == 128 and y == 1:
        assert max(frame[1] for frame in native[bar:bar + 1024]) > 2097152 * 1.5

    if evidence:
        path = evidence / f"reverse-{bar}-{x:g}-{y:g}-{block_size}.s32-f32"
        with path.open("wb") as file:
            for signal, reference, output in zip(source, native, candidate):
                file.write(pack("<4i2f", *signal, *reference, *output))


def replay_tags(effect, probe, bar, size, states):
    effect.start(True, states[0][1], 1, bar, False)
    tape = bytearray()
    native = []
    for (start, x, enabled), (stop, _, _) in zip(states, states[1:]):
        effect.pad(x, 1)
        effect.enable(enabled)
        for pos, count in blocks(start, stop, size):
            left, right, output = render_tagged(effect, pos, count)
            native.extend(zip(*output))
            tape.extend(pack("<IIddd", count, enabled, 44100 * 240 / bar, x, 1))
            tape.extend(pack(f"<{2 * count}i", *(v for pair in zip(left, right) for v in pair)))
    result = run([probe, "44100", "reverse"], input=tape, capture_output=True, check=True)
    actual = list(iter_unpack("<2f", result.stdout))
    assert len(actual) == len(native) == states[-1][0]
    assert all(right == (1 << 20) / Q24 for _, right in actual)
    return native, actual


def tag_errors(reference, actual, start):
    level = 1 << 20
    return [abs((l / r - a / b) * level / 16)
            for (l, r), (a, b) in zip(reference[start:], actual[start:])
            if abs(r / level - 1) < 0.003]


def check_seams(effect, probe, evidence):
    # Use a frame tag on the left and a gain reference on the right.
    cases = (
        (22050, 8268, 0.25, 128),
        (32768, 12288, 0.5, 128),
        (32768, 12288, 0.75, 512),
        (32768, 12288, 1, 128),
        (88200, 33075, 0, 256),
        (88200, 33075, 0.5, 512),
        (32768, 36864, 0.5, 128),
    )
    for bar, press, x, size in cases:
        capture = max(press, 4 * (bar // 4) - 1)
        end = capture + 84000
        states = ((0, x, False), (press, x, True), (end, x, True))
        native, actual = replay_tags(effect, probe, bar, size, states)
        errors = tag_errors(native, actual, capture + 2800)
        assert len(errors) >= 75000, (bar, press, x, size, len(errors))
        metrics = mean(errors), median(errors)
        print(f"Seams {bar}/{press}, X={x:g}, block {size}: {len(errors)} samples, "
              f"mean {metrics[0]:.3f}, median {metrics[1]:.3f} frames.", flush=True)
        if evidence:
            path = evidence / f"reverse-seams-{bar}-{press}-{x:g}-{size}.s32-f32"
            path.write_bytes(b"".join(pack("<2i2f", *ref, *candidate)
                                      for ref, candidate in zip(native, actual)))
        assert metrics[0] < 4, (bar, press, x, size, metrics)


def check_pad_motion(effect, probe, evidence):
    cases = (
        (32768, 10922, 60300, 0.125, 1, 128),
        (32768, 10922, 61490, 0.125, 1, 128),
        (32768, 10922, 61490, 0.125, 1, 32),
        (32768, 10922, 61490, 0.125, 1, 512),
        (32768, 10922, 66585, 0.125, 1, 128),
        (32768, 10922, 61490, 1, 0.125, 128),
        (88200, 33075, 111342, 0.75, 0, 128),
        (88200, 33075, 113100, 0.75, 0, 512),
    )
    for bar, press, motion, old_x, new_x, size in cases:
        states = ((0, old_x, False), (press, old_x, True), (4 * (bar // 4) - 1, old_x, True),
                  (motion, new_x, True), (motion + 7000, old_x, True),
                  (motion + 20900, new_x, True), (motion + 26000, new_x, True))
        native, actual = replay_tags(effect, probe, bar, size, states)
        errors = tag_errors(native, actual, motion)
        assert len(errors) >= 25000, (bar, motion, size, len(errors))
        worst = max(errors)
        print(f"Motion {bar}/{motion}, X={old_x:g} to {new_x:g}, block {size}: "
              f"mean {mean(errors):.3f}, max {worst:.3f} frames.", flush=True)
        if evidence:
            path = evidence / f"reverse-motion-{bar}-{motion}-{old_x:g}-{new_x:g}-{size}.s32-f32"
            path.write_bytes(b"".join(pack("<2i2f", *ref, *candidate)
                                      for ref, candidate in zip(native, actual)))
        assert worst < 4, (bar, motion, old_x, new_x, size, worst)


def check_retouch(probe):
    bar, press, lift, retouch, end = 32768, 12288, 40960, 41344, 45056
    for block_size in (16, 64, 512):
        tape = bytearray()
        for begin, stop, enabled, level in (
            (0, press, False, 2097152), (press, lift, True, 2097152), (lift, retouch, False, 4194304),
            (retouch, end, True, 4194304),
        ):
            for _, count in blocks(begin, stop, block_size):
                tape.extend(pack("<IIddd", count, enabled, 44100 * 240 / bar, 0.5, 1))
                tape.extend(pack(f"<{count * 2}i", *([level, -level] * count)))
        raw = run([probe, "44100", "reverse"], input=tape, capture_output=True, check=True).stdout
        output = list(iter_unpack("<2f", raw))
        assert len(output) == end
        assert output[retouch:] == [(0.25, -0.25)] * (end - retouch)
    print("Three warm retouches kept short, valid history and excluded the previous capture.")


def check_amount_slew(effect, probe, evidence):
    bar, level = 32768, 1 << 20
    events = ((0, False, 1), (12288, True, 1), (bar, True, 1), (60300, True, 0.25),
              (67049, True, 0.75), (71700, True, 0), (76200, True, 1),
              (81099, False, 1), (83500, False, 0))
    reference = None
    for size in (32, 128, 512):
        effect.start(True, 0.5, 1, bar, False)
        tape, native = bytearray(), []
        for (start, enabled, amount), (stop, _, _) in zip(events, events[1:]):
            effect.pad(0.5, amount)
            effect.enable(enabled)
            right = level if start < bar else 0
            for pos, count in blocks(start, stop, size):
                native.extend(effect.render(pos, [level] * count, [right] * count)[1])
                tape.extend(pack("<IIddd", count, enabled, 44100 * 240 / bar, 0.5, amount))
                tape.extend(pack(f"<{count * 2}i", *([level, right] * count)))
        output = run([probe, "44100", "reverse"], input=tape, capture_output=True, check=True).stdout
        assert reference is None or output == reference
        reference = output
        actual = list(iter_unpack("<2f", output))
        assert len(actual) == len(native) == events[-1][0]
        assert all(l == level / Q24 for l, _ in actual)
        error = 0
        for (start, _, amount), (_, _, previous) in zip(events[3:7], events[2:6]):
            duration = int(abs(amount - previous) * 256)
            assert actual[start + duration - 1][1] == amount * level / Q24
            assert abs(actual[start + duration - 2][1] - amount * level / Q24) == level / Q24 / 256
            error = max(error, max(abs(native[i] / level - actual[i][1] * Q24 / level)
                                   for i in range(start, start + 512)))
        lift = events[-2][0]
        assert all(r == 0 for _, r in actual[lift + 256:])
        if evidence:
            path = evidence / f"reverse-amount-{size}.s32-f32"
            path.write_bytes(b"".join(pack("<if", ref, r) for ref, (_, r) in zip(native, actual)))
        print(f"Amount block {size}: max active gain difference {error:.8f}.", flush=True)
        assert error < 0.008, (size, error)


if __name__ == "__main__":
    target = Path(argv[3]) if len(argv) > 3 else None
    if target:
        target.mkdir(exist_ok=True, parents=True)
    reverse = NativeGrainEffect()
    check_windows(reverse, argv[2])
    cases = 0
    for bar, x in product((22050, 32768), (0.25, 0.5, 0.75)):
        for size in (32, 128, 512):
            paired(reverse, argv[2], bar, x, 1, size, target if size == 128 else None)
            cases += 1
    for amount in (0, 0.5):
        paired(reverse, argv[2], 32768, 0.5, amount, 128, target)
        cases += 1
    print(f"{cases} paired timing, mix and release cases passed.")
    check_retouch(argv[2])
    check_amount_slew(reverse, argv[2], target)
    check_seams(reverse, argv[2], target)
    check_pad_motion(reverse, argv[2], target)
