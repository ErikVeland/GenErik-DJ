"""Replay the archived Digital LoFi pad and stereo renderer for effect type 8."""

from math import cos, sin
from pathlib import Path
from struct import iter_unpack, pack, unpack
from subprocess import run
from sys import argv

from arm_delay_release import FixedDelay, arm, float_word, get, put, stack


class NativeLoFi(FixedDelay):
    def start(self, x, y, enabled):
        self.allocation = self.heap
        arm.mem_write(self.effect, bytes(0x154))
        self.call(0x19AC0C, self.effect)
        assert get(self.effect)[0] == 0x7A2C0C
        self.pad(x, y)
        self.enable(enabled)

    def pad(self, x, y):
        self.call(0x19AD1C, self.effect, float_word(x), float_word(y))

    def enable(self, enabled):
        self.call(0x19B92C, self.effect, int(enabled))

    def render(self, left, right):
        count = len(left)
        arm.mem_write(self.left, pack(f"<{count}i", *left))
        arm.mem_write(self.right, pack(f"<{count}i", *right))
        put(stack, self.right, count, 0)
        self.call(0x19B970, self.effect, 0, 0, self.left, count=3500 * count)
        return tuple(
            unpack(f"<{count}i", arm.mem_read(address, count * 4)) for address in (self.left, self.right)
        )


SAMPLE_SCALE = 1 << 24
CASES = (
    ("sample-clock", 256, ((0, 1, True, 12000),)),
    ("coarse", 256, ((1, 1, True, 8192),)),
    ("centre", 256, ((0.5, 0.7, True, 8192),)),
    ("clock-cutoff", 256, ((0.72, 1, True, 8192),)),
    ("zero-amount", 64, ((0, 0, True, 4096),)),
    ("lift", 32, ((0.5, 1, True, 2048), (0.5, 1, False, 2048))),
    ("short-lift", 1, ((0.5, 1, True, 408), (0.5, 1, False, 408))),
    ("retouch", 17, ((0.5, 1, True, 2048), (0.5, 1, False, 512), (0.5, 0.75, True, 2048))),
    ("bypass-first", 128, ((0.6, 0.75, False, 512), (0.6, 0.75, True, 2048))),
    ("cross-pad", 128, ((1, 1, True, 2560), (0.5, 0.75, True, 2048),
                        (0.72, 0.5, True, 2048), (0, 1, True, 4096))),
)


def replay(effect, recipe, block_size):
    controls = bytearray()
    native = []
    source = []
    previous = None
    position = 0
    for x, y, enabled, frames in recipe:
        for start in range(0, frames, block_size):
            count = min(block_size, frames - start)
            if previous is None:
                effect.start(x, y, enabled)
            else:
                if previous[:2] != (x, y) or (enabled and not previous[2]):
                    effect.pad(x, y)
                if enabled != previous[2]:
                    effect.enable(enabled)
            left = [int(6838126 * sin(frame * 0.072)) for frame in range(position, position + count)]
            right = [int(3913582 * cos(frame * 0.035)) for frame in range(position, position + count)]
            native.extend(zip(*effect.render(left, right)))
            source.extend(zip(left, right))
            controls.extend(pack("<IIddd", count, enabled, 120, x, y))
            controls.extend(pack(f"<{2 * count}i", *(sample for pair in zip(left, right) for sample in pair)))
            position += count
            previous = x, y, enabled
    return controls, source, native


def check_renderer(effect, probe, evidence):
    total = 0
    peak = 0
    for label, block_size, recipe in CASES:
        controls, source, native = replay(effect, recipe, block_size)
        result = run([probe, "44100", "lofi"], input=controls, check=True, capture_output=True)
        candidate = list(iter_unpack("<2f", result.stdout))
        assert len(candidate) == len(native) == len(source)
        error = max(
            abs(actual * SAMPLE_SCALE - expected)
            for stereo_actual, stereo_expected in zip(candidate, native)
            for actual, expected in zip(stereo_actual, stereo_expected)
        )
        if evidence:
            with (evidence / f"{label}.s32-f32").open("wb") as file:
                for signal, reference, rendered in zip(source, native, candidate):
                    file.write(pack("<4i2f", *signal, *reference, *rendered))
        assert error <= 3, (label, error)
        total += len(candidate)
        peak = max(peak, error)
        print(f"{label}: {len(candidate)} stereo frames, peak error {error:.3f} Q24 counts")
    print(f"{len(CASES)} paired cases, {total} stereo frames, peak error {peak:.3f} Q24 counts")


if __name__ == "__main__":
    evidence = Path(argv[3]) if len(argv) > 3 else None
    if evidence:
        evidence.mkdir(exist_ok=True, parents=True)
    check_renderer(NativeLoFi(), argv[2], evidence)
