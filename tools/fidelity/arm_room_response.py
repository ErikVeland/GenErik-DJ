"""Measure the archived Reverb feedback routing and replay its wet tail."""

from itertools import product
from math import exp, expm1, pi
from struct import unpack

from unicorn import UC_HOOK_CODE

from arm_reverb_release import NativeReverb, arm, get, put


feedback_matrix = (
    (1, 1, 1, 1, -1, -1, -1, -1),
    (1, 1, -1, -1, 1, 1, -1, -1),
    (1, 1, -1, -1, -1, -1, 1, 1),
    (1, -1, 1, -1, 1, -1, 1, -1),
    (1, -1, 1, -1, -1, 1, -1, 1),
    (1, -1, -1, 1, 1, -1, -1, 1),
    (1, -1, -1, 1, -1, 1, 1, -1),
    (1, 1, 1, 1, 1, 1, 1, 1),
)
input_channels = (0, 1, 1, 0, 1, 0, 0, 1)
delay_frames = (7485, 7057, 6655, 6279, 5923, 5589, 5269, 4959)
block = 64
amplitude = 1 << 22


def check_matrix(reverb):
    captured = []

    def capture(cpu, _address, _size, _data):
        captured[:] = [unpack("<i", cpu.mem_read(reverb.effect + 0x48 + 256 * line, 4))[0]
                       for line in range(8)]

    hook = arm.hook_add(UC_HOOK_CODE, capture, begin=0x1A44BE, end=0x1A44BE)
    for path in range(10):
        reverb.start(False, 0.5, 1)
        arm.mem_write(reverb.left, bytes(block * 4))
        arm.mem_write(reverb.right, bytes(block * 4))
        if path < 2:
            target = (reverb.left, reverb.right)[path]
            route = tuple(int(path == source) for source in input_channels)
        else:
            target = reverb.effect + 0x12F8 + 272 * (path - 2)
            route = tuple(row[path - 2] for row in feedback_matrix)
        put(target, amplitude)
        reverb.call(0x1A4082, reverb.effect, reverb.left, reverb.right, count=95000)
        assert captured == [sign * amplitude for sign in route]
        output = [get(address)[0] for address in (reverb.left, reverb.right)]
        if path < 2:
            assert output == [0, 0]
        else:
            assert output[(path - 2) % 2] > 0
            assert output[(path - 1) % 2] == 0
    arm.hook_del(hook)


def q24(reverb, offset, count):
    return tuple(integer / (1 << 24) for integer in unpack(f"<{count}i", arm.mem_read(reverb.effect + offset, count * 4)))


def render(reverb, x, y, source, frames):
    reverb.start(False, x, y)
    delays = tuple(get(reverb.effect + 0xA74 + 272 * line)[0] for line in range(8))
    assert delays == delay_frames
    output_direct, output_now, output_previous = q24(reverb, 0x2C, 3)
    assert output_direct == 0
    filters = []
    for line in range(8):
        gain, damping, initial = q24(reverb, 0x12E8 + 272 * line, 3)
        assert initial == 0
        filters.append((gain, 1 + damping))
    output = [], []
    for _ in range(8):
        reverb.render([0] * block)
    for frame in range(0, frames, block):
        stereo = [[0] * block for _ in range(2)]
        if frame == 0:
            stereo[source][0] = amplitude
        for destination, values in zip(output, reverb.render(*stereo)):
            destination.extend(values)
    output[source][0] -= amplitude
    return output, filters, (output_now, output_previous)


def parameters(x):
    seconds = min(10, 0.2 + 20 * x)
    decay = -6.90775527898214 / (44100 * seconds)
    pole = exp(-2 * pi * 5000 / 44100)
    first_delay = delay_frames[0] + block
    filters = []
    for delay in delay_frames:
        length = delay + block
        damping = pole * length / first_delay
        filters.append(((damping - 1) * 0.353553390593274 * exp(decay * length), damping))
    current = -4 * expm1(2 * decay * 7552)
    return filters, (current, -current * pole)


def predicted_impulse(source, amount, frames, filters, output_filter):
    delay_lines = [[0] * (length + block) for length in delay_frames]
    positions = [0] * len(delay_lines)
    feedback = [0] * len(delay_lines)
    previous_sum = [0, 0]
    output = [], []
    for frame in range(frames):
        for line, (gain, damping) in enumerate(filters):
            sample = delay_lines[line][positions[line]]
            feedback[line] = damping * feedback[line] + gain * sample
        for destination, samples in enumerate(output):
            summed = sum(feedback[destination::2])
            samples.append(summed * output_filter[0] + previous_sum[destination] * output_filter[1])
            previous_sum[destination] = summed
        for line, row in enumerate(feedback_matrix):
            injected = amount if frame == 0 and input_channels[line] == source else 0
            delay = delay_lines[line]
            position = positions[line]
            delay[position] = injected + sum(sign * value for sign, value in zip(row, feedback))
            positions[line] = (position + 1) % len(delay)
    return output


if __name__ == "__main__":
    reverb = NativeReverb()
    check_matrix(reverb)
    frames = 32768
    peak_error = 0
    cases = 0
    for x, y, source in product((0, 0.075, 0.2, 0.5, 1), (0.5, 1), (0, 1)):
        rendered, filters, output_filter = render(reverb, x, y, source, frames)
        expected_filters, expected_output = parameters(x)
        assert all(abs(actual - expected) < 0.000002
                   for observed, calculated in zip(filters + [output_filter], expected_filters + [expected_output])
                   for actual, expected in zip(observed, calculated))
        # The return uses Q15 on the effect input. Full gain uses the copy path.
        amount = 1 if y == 1 else int(32767 * y) / 32768
        predicted = predicted_impulse(source, amount, frames, expected_filters, expected_output)
        error = max(abs(actual / amplitude - expected)
                    for channel in range(2)
                    for actual, expected in zip(rendered[channel], predicted[channel]))
        assert error < 0.00003, (x, y, source, error)
        peak_error = max(peak_error, error)
        cases += 1
    print(f"Ten matrix input paths and {cases} stereo wet tails passed. Peak error: {peak_error:.8f}")
