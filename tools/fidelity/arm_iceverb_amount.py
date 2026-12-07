"""Measure Iceverb wet level and release time across the archived Y axis."""

from itertools import product

from arm_reverb_release import NativeReverb


def impulse(reverb, size, amount, source):
    block, first, amplitude = 256, 2048, 1 << 22
    reverb.start(True, size, amount)
    output = [], []
    for frame in range(0, 24_000, block):
        signal = [[0] * block for _ in range(2)]
        if frame == first:
            signal[source][0] = amplitude
        for destination, rendered in zip(output, reverb.render(*signal)):
            destination.extend(rendered)
    output[source][first] -= amplitude
    reverb.enable(False)
    return output, reverb.remaining()


if __name__ == "__main__":
    iceverb = NativeReverb()
    cases = 0
    for size, source in product((0, 0.5, 1), (0, 1)):
        reference, _ = impulse(iceverb, size, 0.5, source)
        assert all(max(map(abs, channel)) > 500 for channel in reference)
        for amount in (0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 1):
            response, countdown = impulse(iceverb, size, amount, source)
            assert abs(countdown - int(44_100 * (4.5 + 4.603 * amount))) <= 1
            if amount >= 0.5:
                assert response == reference
            else:
                for samples, maximum in zip(response, reference):
                    error = max(abs(actual - expected * 2 * amount) for actual, expected in zip(samples, maximum))
                    assert error <= 3, (size, source, amount, error)
            cases += 1
    print(f"{cases} archived Iceverb cases passed. Wet level rises to the midpoint and stays flat above it.")
    print("The release countdown follows the full Y axis, including above the midpoint.")
