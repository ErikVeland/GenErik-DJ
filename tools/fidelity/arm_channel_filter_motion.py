"""Replay the archived channel filter across centre and back to dry."""

from itertools import product
from math import pi, sin
from struct import unpack

from arm_channel_filter import ChannelFilter, arm, as_float, float_word, get, put, stack


class FilterMotion(ChannelFilter):
    def reset(self):
        self.call(0x1AAC56, self.effect)
        self.cursor = 0

    def axes(self, x, y):
        self.call(0x1AAD30, self.effect, float_word(x), float_word(y))

    def enable(self, enabled):
        self.call(0x1AADF0, self.effect, int(enabled))

    def controls(self):
        words = (get(self.effect + offset)[0] for offset in (0x40, 0x54, 0x68))
        return tuple(map(as_float, words))

    def targets(self):
        words = (get(self.effect + offset)[0] for offset in (0x44, 0x58, 0x6C))
        return tuple(map(as_float, words))

    def render_next(self, count):
        start = self.cursor
        signal = [round(1_000_000 * sin(2 * pi * 997 * frame / 44_100)) for frame in range(start, start + count)]
        put(self.left, *signal)
        arm.mem_write(self.right, bytes(count * 4))
        put(stack, self.right, count, 0)
        self.call(0x1AAE10, self.effect, 0, 0, self.left, count=800 * count)
        self.cursor += count
        assert arm.mem_read(self.right, count * 4) == bytes(count * 4)
        return signal, unpack(f"<{count}i", arm.mem_read(self.left, count * 4))


def compare_controls(filter, before, elapsed):
    keep = 0.99**elapsed
    for current, start, target in zip(filter.controls(), before, filter.targets()):
        assert abs(current - (target + (start - target) * keep)) < 5e-6


def check_crossing(filter, start, resonance, target_resonance):
    filter.reset()
    filter.axes(start, resonance)
    filter.enable(True)
    filter.render_next(2048)
    initial_side = 2 if start < 0.5 else 1
    other_side = 3 - initial_side
    assert get(filter.effect + 0xD8)[0] == initial_side
    before = filter.controls()
    filter.axes(1 - start, target_resonance)
    elapsed = 0
    for count in (1, 4, 11, 16, 32, 4, 1, 59, 128, 256):
        filter.render_next(count)
        elapsed += count
        compare_controls(filter, before, elapsed)
        assert get(filter.effect + 0xD8)[0] == (initial_side if elapsed < 69 else other_side)


def check_release(filter, x, y):
    filter.reset()
    filter.axes(x, y)
    before = filter.controls()
    filter.enable(True)
    elapsed = 0
    for count in (1, 15, 48, 192, 768, 1024):
        filter.render_next(count)
        elapsed += count
        compare_controls(filter, before, elapsed)

    # Render the same source and filter history with and without a release.
    state = bytes(arm.mem_read(filter.effect, 0xDC))
    cursor = filter.cursor
    _, held = filter.render_next(1024)
    arm.mem_write(filter.effect, state)
    filter.cursor = cursor
    before = filter.controls()
    filter.enable(False)
    dry, first = filter.render_next(128)
    compare_controls(filter, before, 128)
    filter.enable(False)
    remainder, last = filter.render_next(896)
    compare_controls(filter, before, 1024)
    for frame, (source, wet, released) in enumerate(zip(dry + remainder, held, first + last), 1):
        expected = source + (wet - source) * 0.99**frame
        assert abs(released - expected) < 6, (x, y, frame, released, expected)


def print_audio_reference(filter):
    filter.reset()
    filter.render_next(256)
    indices = (0, 4, 15, 31, 63, 67, 68, 95, 127, 255, 511, 1023)
    for label, x, y, enabled in (
        ("engage", 0.2, 0.25, True), ("cross-to-high", 0.8, 0.9, True), ("cross-to-low", 0.2, 0.5, True),
        ("centre", 0.5, 0.5, True), ("high-shoulder", 0.6, 0.75, True), ("release", 0.6, 0.75, False),
    ):
        filter.axes(x, y)
        filter.enable(enabled)
        _, audio = filter.render_next(2048)
        print(label, [audio[i] for i in indices])


if __name__ == "__main__":
    filter = FilterMotion()
    crossing = list(product((0.2, 0.8), (0, 0.5, 1), (0, 0.5, 1)))
    for args in crossing:
        check_crossing(filter, *args)
    release = list(product((0.2, 0.8), (0, 0.5, 1)))
    for args in release:
        check_release(filter, *args)
    print(f"{len(crossing)} crossing sequences and {len(release)} enable and release sequences passed.")
    print_audio_reference(filter)
