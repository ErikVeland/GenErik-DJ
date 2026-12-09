"""Replay TDJ1 deck trim before its effect slots."""

from itertools import product
from math import floor, log10
from struct import unpack

from arm_channel_filter import float_word
from arm_channel_volume import ChannelVolume
from arm_hotcue_launch import arm, get, put, stack


class DeckTrim(ChannelVolume):
    def reset(self):
        super().reset()
        self.call(0x17D5AC, self.mixer + 0x88)
        self.set_trim(1)

    def set_trim(self, gain):
        arm.mem_write(self.queue, bytes(0x44))
        put(self.queue, 7)
        put(self.queue + 0x40, float_word(gain))
        put(self.mixer + 0x48, 0, 1)
        self.call(0x1719C8, self.mixer)
        return get(self.mixer + 0x8C)[0] / self.unity

    def render_trim(self, frames):
        put(self.left, *([self.unity // 8] * frames))
        put(self.right, *([-self.unity // 8] * frames))
        # Use the deck buffer without active effects, as for a deck with no FX sends.
        arm.mem_write(self.mixer + 0x3C, b"\x01")
        put(stack, 0)
        self.call(0x171C84, self.mixer, 0, 0, frames, count=1000 * frames)
        return tuple(
            unpack(f"<{frames}i", arm.mem_read(buffer, frames * 4))
            for buffer in (self.left, self.right)
        )


def db_code(gain):
    index = floor(gain * 2048)
    if index < 2:
        return -(1 << 31)
    return int(20 * log10(index / 2048) * (1 << 25))


if __name__ == "__main__":
    replay = DeckTrim()
    cases = 0
    for frames, (old, new) in product(
        (32, 64, 128, 255, 256, 512, 1024),
        ((1, 0), (0, 1), (1, 4), (4, 1), (0.25, 2), (2, 0.25), (1, 0.75), (0.75, 1), (1, -1)),
    ):
        replay.reset()
        assert replay.set_trim(old) == old
        replay.render_trim(frames)
        assert replay.set_trim(new) == max(0, new)
        left, right = replay.render_trim(frames)
        start, end = db_code(old), db_code(max(0, new))
        step = int(end / frames) - int(start / frames)
        for index, sample in enumerate(left):
            expected = int(10 ** (((start + step * index) >> 19) / 1280) * (1 << 21))
            assert abs(sample - expected) <= 1
        assert all(abs(l + r) <= 1 for l, r in zip(left, right))
        held_left, held_right = replay.render_trim(frames)
        steady = max(0, new) * (1 << 21)
        assert held_left == (steady,) * frames and held_right == (-steady,) * frames
        cases += 1
    print(f"{cases} archived trim sweeps passed, including reset to unity and silence at nonpositive targets.")
