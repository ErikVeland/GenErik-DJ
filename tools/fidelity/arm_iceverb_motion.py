"""Replay Iceverb sweeps, lift and re-engagement in the archived renderer."""

from itertools import product

from arm_channel_filter import float_word
from arm_iceverb_response import amplitude
from arm_reverb_release import NativeReverb, as_float, get


sample_offsets = (0, 4, 255, 1000, 2662, 4096, 4100, 4200, 4600, 6758, 8192,
                  8196, 8300, 8800, 10854, 12288, 12292, 12388, 14950, 15100, 15900)
archived_left = (1, 11, -19, -41, -667, 153, 165, -341, -1514, -193, -1346,
                 -589, 2302, -1571, -1305, 146, -1618, 6211, 3640, -2127, 2486)
archived_right = (0, 0, 0, 0, 0, -791, -861, 1396, 447, -2022, -2418,
                  -2169, 3371, -444, 1672, 4680, 4465, -3203, 6476, -590, -298)


def values(reverb, offsets):
    return [as_float(get(reverb.effect + offset)[0]) for offset in offsets]


def replay(reverb, source, block):
    reverb.start(True, 0.25, 0.3)
    for _ in range(16384 // block):
        reverb.render([0] * block)
    output = [], []
    level_fields = (0xCC, 0xE0, 0xF4)
    target_fields = (0xD0, 0xE4, 0xF8)
    for position in range(0, 16384, block):
        if position == 4096:
            reverb.call(0x1A1AFC, reverb.effect, float_word(0.75), float_word(0.45))
        if position == 8192:
            reverb.enable(False)
        if position == 12288:
            reverb.enable(True)
        previous = values(reverb, level_fields)
        targets = values(reverb, target_fields)
        input_pcm = [[0] * block for _ in range(2)]
        if position % 4096 == 0:
            input_pcm[source][0] = amplitude
        for destination, samples in zip(output, reverb.render(*input_pcm)):
            destination.extend(samples)
        for actual, start, target in zip(values(reverb, level_fields), previous, targets):
            expected = target + (start - target) * 0.99 ** block
            assert abs(actual - expected) < 0.00001, (position, block, actual, expected)
    for position in range(0, 16384, 4096):
        output[source][position] -= amplitude
    return tuple(output)


if __name__ == "__main__":
    reverb = NativeReverb()
    for source, block in product((0, 1), (64, 128, 256)):
        result = replay(reverb, source, block)
        for observed, archived in zip(result, (archived_left, archived_right)):
            error = max(abs(observed[frame] - expected) for frame, expected in zip(sample_offsets, archived))
            assert error <= 1, (source, block, error)
    print("Six archived Iceverb renders passed across both inputs and three callback sizes.")
    print("The angle, return gain and feed keep 99% of their previous value per 44.1 kHz sample.")
