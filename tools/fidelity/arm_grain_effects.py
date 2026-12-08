"""Replay the archived Transpose and Reverse effects selected by menu types 28 and 29."""

from math import log2
from pathlib import Path
from struct import iter_unpack, pack, unpack, unpack_from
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


def check_transpose_audio(effect, probe):
    level = 1048576
    q24 = 16777216
    for x, amount, press, bar in (
        (0.25, 1, 0, 88200), (0.75, 1, 0, 120000), (1, 1, 0, 88200),
        (0.25, 1, 16000, 88200), (0.75, 0.5, 16000, 88200), (1, 1, 16000, 88200),
        (0.75, 0, 16000, 88200),
    ):
        effect.start(False, x, amount, bar, False)
        assert get(effect.effect + 0xB8)[0] + 1 == 6880
        release = press + 32000
        commands = bytearray()
        native = []
        for start, end, enabled in ((0, press, False), (press, release, True), (release, release + 1024, False)):
            effect.enable(enabled)
            for position in range(start, end, 512):
                count = min(512, end - position)
                left, right, output = render_tagged(effect, position, count)
                native.extend(zip(*output))
                commands.extend(pack("<IIddd", count, enabled, 44100 * 240 / bar, x, amount))
                for frame in zip(left, right):
                    commands.extend(pack("<ii", *frame))
        result = run([probe, "44100", "transpose"], input=commands, capture_output=True, check=True)
        actual = list(iter_unpack("<2f", result.stdout))
        assert len(actual) == len(native)
        gain_error, error_frame = max(
            (abs(native[i][1] - actual[i][1] * q24) / level, i) for i in range(512, release))
        assert gain_error < 0.003, (x, amount, press, gain_error, error_frame)
        assert all(r * q24 == level and l * q24 == 16 * (i + 1)
                   for i, (l, r) in enumerate(actual[:max(press, 6879)]))
        for i in range(release + 256, release + 1024):
            assert (actual[i][0] * q24, actual[i][1] * q24) == (16 * (i + 1), level)
        for i in range(release + 512, release + 1024):
            assert native[i] == (16 * (i + 1), level), (i, native[i])
        stationary = range(release - 12000, release)
        native_delay = sum(i + 1 - native[i][0] / native[i][1] * (level / 16) for i in stationary)
        actual_delay = sum(i + 1 - actual[i][0] / actual[i][1] * (level / 16) for i in stationary)
        native_delay /= len(stationary)
        actual_delay /= len(stationary)
        assert abs(native_delay - actual_delay) < 12, (x, amount, press, native_delay, actual_delay)
        print(f"Transpose x={x:g} y={amount:g} press={press}: "
              f"peak gain error {gain_error:.6f}, mean delay archive {native_delay:.2f}, renderer {actual_delay:.2f}.",
              flush=True)


def check_transpose_motion(effect, probe):
    for block, start, end in ((128, 0.25, 1), (512, 0.25, 1), (128, 1, 0.25), (512, 1, 0.25),
                              (128, 0.5, 0.75), (128, 0.01, 0.9), (128, 0.9, 0.01)):
        effect.start(False, start, 1, 88200)
        warm, reverse, finish = 32768, 49152, 65536
        commands = bytearray()
        native = []
        for position in range(0, finish, block):
            x = end if warm <= position < reverse else start
            if position in (warm, reverse):
                effect.pad(x, 1)
            _, _, output = render_tagged(effect, position, block)
            native.append((effect.value(0x44), effect.value(0xE8), effect.value(0xF8),
                           effect.value(0x134), output))
            commands.extend(pack("<IIddd", block, 1, 120, x, 1))
            for frame in range(position, position + block):
                commands.extend(pack("<ii", 16 * (frame + 1), 1048576))

        response = run([probe, "44100", "transpose-motion"], input=commands, capture_output=True, check=True).stdout
        size = block * 8 + 48
        assert len(response) == len(native) * size
        errors = []
        separate_rates = False
        for index in range(warm // block, len(native)):
            offset = index * size
            pad, ratio, window, phase, first, second = unpack_from("<6d", response, offset + block * 8)
            x, native_ratio, native_window, native_phase, (left, right) = native[index]
            app_audio = list(iter_unpack("<2f", response[offset:offset + block * 8]))
            position = index * block
            separate_rates |= abs(first - second) > 0.02
            delay_error = 0
            for sample, ((l, r), old_l, old_r) in enumerate(zip(app_audio, left, right), position):
                assert r > 0 and old_r > 0, sample
                delay_error += (l / r - old_l / old_r) * 65536
            gain_error = abs(sum(r * 16 for _, r in app_audio) - sum(right) / 1048576) / block
            errors.append((abs(pad - x), abs(ratio - native_ratio), abs(window - native_window),
                           abs((phase - native_phase + 0.25) % 0.5 - 0.25), abs(delay_error) / block, gain_error))
        peaks = tuple(map(max, zip(*errors)))
        assert separate_rates, (start, end, block)
        assert all(error < limit for error, limit in zip(peaks, (0.000008, 0.0018, 4, 0.0018, 12, 0.035))), peaks
        mean_delay_error = sum(case[4] for case in errors) / len(errors)
        print(f"{block} frames {start:g} to {end:g} and back: max ratio error {peaks[1]:.6f}, "
              f"max window error {peaks[2]:.3f} frames, mean read delay error {mean_delay_error:.3f} frames, "
              f"peak read delay error {peaks[4]:.3f}, peak mean gain error {peaks[5]:.4f}.", flush=True)


def check_transpose_amount(effect, probe):
    from compare_flanger import gain_slew

    scale, unity = 16777216, 32768
    for block in (32, 128, 512):
        effect.start(False, 0.75, 0.2, 88200)
        commands, gains, expected = bytearray(), [], []
        position = 0
        wet_signal = ()

        def capture_wet(cpu, _address, _size, _data):
            nonlocal wet_signal
            addresses = get(effect.effect + 0x28, 2)
            wet_signal = tuple(unpack(f"<{count}i", cpu.mem_read(at, 4 * count)) for at in addresses)

        stages = ((0.2, True, 32768), (0.65, True, 1024), (0.3, True, 1024), (1, True, 512),
                  (1, False, 17), (1, True, 1536), (0.65, True, 1024), (0.65, False, 256),
                  (0.65, True, 2560), (0, True, 200), (1, True, 1024), (0.001, True, 512),
                  (0.23, True, 128), (0.23, False, 1024))
        hook = arm.hook_add(UC_HOOK_CODE, capture_wet, begin=0x1AA01A, end=0x1AA01A)
        try:
            for amount, enabled, frames in stages:
                if enabled:
                    effect.pad(0.75, amount)
                effect.enable(enabled)
                for offset in range(0, frames, block):
                    count = min(block, frames - offset)
                    current = unpack("<6H", arm.mem_read(effect.effect + 0x30, 12))
                    native_dry, _ = gain_slew(current[0], current[1], count)
                    native_wet, _ = gain_slew(current[3], current[4], count)
                    left, right, output = render_tagged(effect, position, count)
                    position += count
                    commands.extend(pack("<IIddd", count, enabled, 120, 0.75, amount))
                    for sample in zip(left, right):
                        commands.extend(pack("<ii", *sample))
                    for dg, wg, l, r, wl, wr, al, ar in zip(native_dry, native_wet, left, right, *wet_signal, *output):
                        archive_dry = unity if not enabled and not (current[3] or current[4]) else dg
                        mixed = ((l * archive_dry >> 15) + (wl * wg >> 15),
                                 (r * archive_dry >> 15) + (wr * wg >> 15))
                        assert max(abs(al - mixed[0]), abs(ar - mixed[1])) <= 2, (block, position, current, mixed, al, ar)
                        if not current[4] and not wg and dg >= 32640:
                            dg = unity
                        gains.append((dg / unity, wg / unity))
                        expected.append(((l * dg + wl * wg) / unity / scale, (r * dg + wr * wg) / unity / scale))
        finally:
            arm.hook_del(hook)

        result = run([probe, "44100", "transpose-gains"], input=commands, capture_output=True, check=True).stdout
        actual_gains = list(iter_unpack("<2f", result))
        assert actual_gains[32768:] == gains[32768:], block
        result = run([probe, "44100", "transpose"], input=commands, capture_output=True, check=True).stdout
        audio = list(iter_unpack("<2f", result))
        assert len(audio) == len(expected)
        error = max(abs(a - b) for actual, reference in zip(audio[32768:], expected[32768:])
                    for a, b in zip(actual, reference))
        print(f"Transpose Y at {block} frames: {len(audio) - 32768} dry/wet gain pairs matched, "
              f"peak stereo difference {error:.8f} of full scale.", flush=True)
        assert error < 0.0015, block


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
    check_factory()
    grain_effect = NativeGrainEffect()
    check_transpose(grain_effect, argv[2])
    if len(argv) > 3 and argv[3] == "--transpose-audio":
        check_transpose_audio(grain_effect, argv[2])
    elif len(argv) > 3 and argv[3] == "--transpose-motion":
        check_transpose_motion(grain_effect, argv[2])
    elif len(argv) > 3 and argv[3] == "--transpose-amount":
        check_transpose_amount(grain_effect, argv[2])
    else:
        destination = Path(argv[3]) if len(argv) > 3 else None
        if destination:
            destination.mkdir(exist_ok=True, parents=True)
        check_reverse(grain_effect, destination)
