"""Measure the first reflection on each stereo path of the archived Reverb."""

from itertools import product

from arm_reverb_release import NativeReverb


amplitude = 1 << 22
arrivals = ((5333, 5987), (5653, 5023))
reference = (
    (0, -59496, -33332, -44832, -78184),
    (0.01, -478936, -346622, -409085, -557420),
    (0.02, -944652, -744603, -841295, -1055849),
    (0.04, -1523441, -1285693, -1402863, -1648530),
    (0.075, -1781790, -1568510, -1674979, -1889923),
    (0.1, -1747014, -1559103, -1653330, -1841049),
    (0.2, -1368336, -1248538, -1309085, -1426911),
    (0.4, -877426, -810189, -844334, -909841),
    (0.49, -751229, -695224, -723693, -778152),
    (1, -751229, -695224, -723693, -778152),
)


def impulse(reverb, size, amount, source, phase, block):
    reverb.start(False, size, amount)
    first = 2048 + phase
    output = [], []
    for position in range(0, first + 6000 + block, block):
        signal = [[0] * block for _ in range(2)]
        if position <= first < position + block:
            signal[source][first - position] = amplitude
        for destination, rendered in zip(output, reverb.render(*signal)):
            destination.extend(rendered)
    return first, output


if __name__ == "__main__":
    reverb = NativeReverb()
    paths = 0
    for (size, *gains), amount, source, phase, block in product(reference, (0.5, 1), (0, 1), (0, 21, 63), (64, 256)):
        first, output = impulse(reverb, size, amount, source, phase, block)
        for destination, signal in enumerate(output):
            onset = first + arrivals[destination][source]
            assert signal[first] == (amplitude if destination == source else 0)
            assert max(map(abs, signal[first + 1:onset])) <= 1
            # The fixed-point gain uses an exact unity path and Q15 below unity.
            gain = 1 if amount == 1 else int(32767 * amount) / 32768
            target = gains[destination * 2 + source] * gain
            assert abs(signal[onset] - target) <= 3, (size, amount, source, destination, signal[onset], target)
            paths += 1
    print(f"{paths} stereo paths passed. Dry audio stays at the impulse frame. The four wet arrivals and gains match the reference.")
