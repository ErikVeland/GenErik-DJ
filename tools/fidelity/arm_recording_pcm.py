"""Replay the archived TDJ1 WAV conversion at and beyond full scale."""

from struct import unpack

from arm_channel_filter import ChannelFilter
from arm_hotcue_launch import arm, put, root, stack
from arm_output_buses import OutputBuses


def replay(left, right):
    left_buffer, right_buffer, output = root + 0x4000, root + 0x5000, root + 0x6000
    frames = len(left)
    put(left_buffer, *left)
    put(right_buffer, *right)
    arm.mem_write(output, bytes(frames * 4))
    put(stack, output)
    ChannelFilter.call(0x2922A2, left_buffer, right_buffer, frames, 0, count=100 * frames)
    return unpack(f"<{frames * 2}h", arm.mem_read(output, frames * 4))


def pcm16(sample, vectorized):
    if not vectorized and sample < -(1 << 24) + 1:
        return -32767
    return min(32767, max(-32768, sample >> 9))


if __name__ == "__main__":
    full_scale = 1 << 24
    points = (
        -2**31, -full_scale * 2, -full_scale - 1, -full_scale, -full_scale + 1, -513, -512, -511, -1,
        0, 1, 511, 512, 513, full_scale - 1, full_scale, full_scale + 1, full_scale * 2, 2**31 - 1,
    )
    comparisons = 0
    for frames in (1, 2, 3, 4, 5, 7, 8, 9, 127, 128, 129, 1024):
        for phase in range(len(points)):
            left = [points[(phase + i) % len(points)] for i in range(frames)]
            right = [points[(phase - i - 1) % len(points)] for i in range(frames)]
            expected = tuple(
                pcm16(sample, frame < frames - frames % 4)
                for frame, pair in enumerate(zip(left, right))
                for sample in pair
            )
            actual = replay(left, right)
            assert actual == expected, (frames, phase, actual[:12], expected[:12])
            comparisons += len(actual)
    print(f"{comparisons} archived PCM16 sample comparisons passed.")
    print("Overload uses +32767 and -32768 in groups of four frames, with -32767 on negative tail overloads.")
    bus = OutputBuses()
    peak = full_scale * 3 // 2
    for master in (0, 0.5, 1):
        bus.controls(master, 0, 0, reset=True)
        out = bus.render_output(5, levels=(peak, -peak, 0, 0))
        assert out[0] == (round(master * peak),) * 5
        assert out[1] == (-round(master * peak),) * 5
        assert replay(*bus.recording) == (32767, -32768) * 4 + (32767, -32767)
    print("Three speaker settings passed with the same overloaded recording input.")
