"""Compare the measured Iceverb DSP stages with complete archived wet renders."""

from itertools import product
from math import pi, sin
from sys import argv

from arm_reverb_release import NativeReverb, as_float, get


diffusion_frames = (763, 227, 2202, 763, 368, 819)
feedback_frames = 2662
amplitude = 1 << 22


def tone_coefficients(x):
    frequency = 440 * 2 ** ((39 + 77 * x - 69) / 12)
    angle = 2 * pi * frequency / 44100
    squared = angle * angle
    # Polynomial approximations used by the archived filter coefficient update.
    alpha = 0.132 * sin(angle)
    cosine = 1 + squared * (-0.49992299 + squared * (0.04166660 + squared * (
        -0.00138884 + squared * (0.0000247609 - squared * 0.0000002605))))
    a0 = 1 + alpha
    return alpha / a0, 2 * cosine / a0, (alpha - 1) / a0


def predicted_impulse(x, amount, frame_count):
    b, a1, a2 = tone_coefficients(x)
    filters = [[0, 0], [0, 0]]
    lines = [[0] * length for length in (*diffusion_frames, feedback_frames)]
    positions = [0] * len(lines)
    previous_feedback = 0
    output = [], []
    for frame in range(frame_count):
        value = 0.509994924 if frame == 0 else 0
        for state in filters:
            forward = b * value
            value = forward + state[0]
            state[0], state[1] = a1 * value + state[1], a2 * value - forward
        for stage in range(6):
            if stage == 2:
                value += 0.858944 * previous_feedback
            position = positions[stage]
            line = lines[stage]
            reflection = 0.5 * value + line[position]
            line[position] = value - 0.5 * reflection
            positions[stage] = (position + 1) % len(line)
            value = reflection
            if stage == 4:
                output[0].append(value * amount)
        position = positions[6]
        previous_feedback = lines[6][position]
        lines[6][position] = value
        positions[6] = (position + 1) % feedback_frames
        output[1].append(previous_feedback * amount * 1.2)
    return output


def archived_impulse(reverb, x, y, source, block, frames):
    reverb.start(True, x, y)
    for _ in range(16384 // block):
        reverb.render([0] * block)
    amount = as_float(get(reverb.effect + 0xD0)[0])
    output = [], []
    for position in range(0, frames, block):
        inputs = [[0] * block for _ in range(2)]
        if position == 0:
            inputs[source][0] = amplitude
        for destination, rendered in zip(output, reverb.render(*inputs)):
            destination.extend(rendered)
    output[source][0] -= amplitude
    return amount, tuple(row[:frames] for row in output)


def archived_silent_interval(reverb, block, left, right, lift=False):
    reverb.start(True, 0.5, 1)
    stop, impulse, end = 4608, 4096, 12800
    tail = [], []
    for position in range(0, end, block):
        if lift and position == stop:
            reverb.enable(False)
        inputs = [[0] * block, [0] * block]
        if position == impulse:
            inputs[0][0], inputs[1][0] = left, right
        output = reverb.render(*inputs)
        if position >= stop:
            for channel, samples in zip(tail, output):
                channel.extend(samples)
    return tail


def check_silent_interval(reverb):
    for block in (128, 512):
        left, right = archived_silent_interval(reverb, block, amplitude, 0)
        assert max(map(abs, left)) > 1000 and max(map(abs, right)) > 1000
        assert left != right
        split = archived_silent_interval(reverb, block, amplitude // 2, amplitude // 2)
        cancel = archived_silent_interval(reverb, block, amplitude, -amplitude)
        released = archived_silent_interval(reverb, block, amplitude, 0, lift=True)
        assert split == released == (left, right)
        assert not any(cancel[0]) and not any(cancel[1])
        print(f"Iceverb {block}-frame blocks: split input and lift retain the stereo tail; opposite polarity cancels.")


if __name__ == "__main__":
    reverb = NativeReverb()
    if argv[2:] == ["--silent-interval"]:
        check_silent_interval(reverb)
        raise SystemExit
    frames = 16384
    peak_error = 0
    for x, y, source, block in product((0, 0.125, 0.25, 0.5, 0.75, 1), (0.3, 1), (0, 1), (128, 256)):
        amount, observed = archived_impulse(reverb, x, y, source, block, frames)
        expected = predicted_impulse(x, amount, frames)
        error = max(abs(target - actual / amplitude)
                    for channel in range(2)
                    for target, actual in zip(expected[channel], observed[channel]))
        assert error < 0.00002, (x, y, source, block, error)
        peak_error = max(peak_error, error)
    print(f"48 archived wet renders passed. Peak impulse error: {peak_error:.8f} of the input.")
