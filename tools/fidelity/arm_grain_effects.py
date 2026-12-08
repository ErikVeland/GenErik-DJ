"""Replay the archived Transpose and Reverse effects selected by menu types 28 and 29."""

from math import log2
from pathlib import Path
from struct import iter_unpack, pack, unpack
from subprocess import run
from sys import argv

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_channel_filter import as_float, float_word
from arm_delay_release import FixedDelay, arm, get, put, regs, stack
from arm_gater_response import NativeGater


class NativeGrainEffect(FixedDelay):
    effect = 0x1600000
    effect_bytes = 0x404000

    def __init__(self):
        super().__init__()
        arm.mem_map(self.effect, self.effect_bytes)
        arm.hook_add(UC_HOOK_CODE, self.divide, begin=0x5D04DC, end=0x5D04DC)
        arm.hook_add(UC_HOOK_CODE, NativeGater.math, begin=0x5D055C, end=0x5D055C)

    @staticmethod
    def divide(cpu, *_):
        words = [cpu.reg_read(reg) for reg in regs[:2]]
        numerator, denominator = unpack("<2i", pack("<2I", *words))
        quotient = abs(numerator) // abs(denominator)
        if (numerator < 0) != (denominator < 0):
            quotient = -quotient
        cpu.reg_write(regs[0], quotient & 0xFFFFFFFF)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def start(self, reverse, x, y, bar, enabled=True):
        self.allocation = self.heap
        self.reverse = reverse
        arm.mem_write(self.effect, bytes(0x334 if reverse else 0x25C))
        self.call(0x1A6B46 if reverse else 0x1A9D24, self.effect, count=1000000)
        assert get(self.effect)[0] == (0x7A2FA0 if reverse else 0x7A3048)
        self.clock(bar)
        self.pad(x, y)
        self.enable(enabled)

    def clock(self, bar):
        low, high = unpack("<2I", pack("<d", bar))
        put(stack, high)
        self.call(0x19EC50, self.effect, 0, 0, low)

    def pad(self, x, y):
        self.call(0x1A6C00 if self.reverse else 0x1A9DDE, self.effect, float_word(x), float_word(y))

    def enable(self, enabled):
        self.call(0x1A6B9C if self.reverse else 0x1A9D7A, self.effect, int(enabled), count=1000000)

    def render(self, position, left, right):
        count = len(left)
        arm.mem_write(self.left, pack(f"<{count}i", *left))
        arm.mem_write(self.right, pack(f"<{count}i", *right))
        put(stack, self.right, count, 0)
        self.call(0x1A6C9C if self.reverse else 0x1A9E40, self.effect,
                  position & 0xFFFFFFFF, position >> 32, self.left, count=10000 * count)
        return tuple(
            unpack(f"<{count}i", arm.mem_read(address, count * 4)) for address in (self.left, self.right)
        )

    def value(self, offset):
        return as_float(get(self.effect + offset)[0])

    def transpose_target(self, x):
        # The block renderer calls this helper with the current smoothed X.
        put(self.effect + 0x78, float_word(x))
        self.call(0x1A8CBC, self.effect)
        ratio = self.value(0xE8) + self.value(0xF0)
        return ratio, self.value(0xE4)


def check_factory():
    for effect_id, expected in ((28, 0x16F712), (29, 0x16F808)):
        offset = unpack("<H", arm.mem_read(0x16F678 + 2 * (effect_id - 1), 2))[0]
        assert 0x16F678 + 2 * offset == expected


def check_transpose(effect, probe):
    xs = sorted({step / 512 for step in range(513)} | {0.48, 0.52} | {step / 48 for step in range(49)})
    result = run([probe, "44100", "transpose-controls"], input=pack(f"<{len(xs)}d", *xs),
                 capture_output=True, check=True)
    controls = list(iter_unpack("<2d", result.stdout))
    assert len(controls) == len(xs)
    effect.start(False, 0.5, 1, 88200)
    worst = 0
    for x, (semitones, _) in zip(xs, controls):
        ratio, window = effect.transpose_target(x)
        difference = abs(12 * log2(ratio) - semitones)
        expected_window = 80 + (0.5 - x) * (132 if x <= 0.5 else 70)
        assert abs(window - expected_window) < 0.0001, (x, window, expected_window)
        assert difference < 0.01, (x, ratio, semitones, difference)
        worst = max(worst, difference)

    positions = [position for _, position in controls]
    restored = run([probe, "44100", "transpose-controls"], input=pack(f"<{len(xs)}d", *positions),
                   capture_output=True, check=True)
    assert [semitones for semitones, _ in controls] == [steps for steps, _ in iter_unpack("<2d", restored.stdout)]
    print(f"{len(xs)} Transpose controls and inverse checks passed. Peak ratio difference {worst:.6f} semitones.")
    print("The archived nominal window parameter falls from 146 ms through 80 ms to 45 ms.")


def render_tagged(effect, start, count):
    left = [16 * (index + 1) for index in range(start, start + count)]
    right = [1048576] * count
    output = effect.render(start, left, right)
    return left, right, output


def check_reverse(effect, evidence):
    for bar in (22050, 32768, 88200):
        effect.start(True, 0.5, 1, bar, False)
        press = bar // 3
        # The archive converts the supplied bar to whole beat frames first.
        capture_frames = (bar // 4) * 4
        for start, end in ((0, press), (press, capture_frames - 1)):
            if start == press:
                effect.enable(True)
            for position in range(start, end, 512):
                left, _, (output, _) = render_tagged(effect, position, min(512, end - position))
                if position > press + 512:
                    assert output == tuple(left)
        assert get(effect.effect + 0xA4)[0] == capture_frames - 1
        assert get(effect.effect + 0xA0)[0] == 0
        render_tagged(effect, capture_frames - 1, 1)
        assert get(effect.effect + 0xA4)[0] == capture_frames
        assert get(effect.effect + 0xA0)[0] == 1
        print(f"Reverse: the cold capture became ready at frame {capture_frames - 1} for a {bar}-frame bar.")

    for x in (0, 0.125, 0.25, 0.5, 0.75, 1):
        effect.start(True, x, 1, 32768, False)
        for pos in range(0, 32768, 1024):
            if pos == 12288:
                effect.pad(x, 1)
                effect.enable(True)
            render_tagged(effect, pos, 1024)
        if evidence:
            capture = (evidence / f"reverse-{x:g}.s32").open("wb")
        read_backwards = False
        try:
            for pos in range(32768, 65536, 1024):
                left, right, outputs = render_tagged(effect, pos, 1024)
                if pos >= 45056:
                    tagged, level = outputs
                    read_backwards |= any(
                        new < old and new_level == old_level
                        for old, new, old_level, new_level in zip(tagged, tagged[16:], level, level[16:])
                    )
                if evidence:
                    for row in zip(left, right, *outputs):
                        capture.write(pack("<4i", *row))
            assert read_backwards
            speed = effect.value(0x228)
            assert abs(speed - (0.01 + 0.99 * x)) < 0.00001
            effect.enable(False)
            left, right, outputs = render_tagged(effect, 65536, 1024)
            next_left, next_right, next_outputs = render_tagged(effect, 66560, 1024)
            assert next_outputs == (tuple(next_left), tuple(next_right))
            if evidence:
                for row in zip(left + next_left, right + next_right, *(a + b for a, b in zip(outputs, next_outputs))):
                    capture.write(pack("<4i", *row))
            print(f"Reverse pad {x:g}: backward rate magnitude {speed:.6f}, dry on the callback after lift.")
        finally:
            if evidence:
                capture.close()


if __name__ == "__main__":
    destination = Path(argv[3]) if len(argv) > 3 else None
    if destination:
        destination.mkdir(exist_ok=True, parents=True)
    check_factory()
    grain_effect = NativeGrainEffect()
    check_transpose(grain_effect, argv[2])
    check_reverse(grain_effect, destination)
