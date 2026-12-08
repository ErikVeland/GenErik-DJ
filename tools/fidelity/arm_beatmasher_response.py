"""Replay the archived EfxBouncy mode selected by Beatmasher (effect 21)."""

from itertools import product
from pathlib import Path
from struct import pack, unpack
from sys import argv

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_delay_release import FixedDelay, arm, float_word, get, put, regs, stack
from arm_gater_response import NativeGater, as_float


class NativeBeatmasher(FixedDelay):
    heap_size = 0x800000

    def __init__(self):
        super().__init__()
        arm.mem_map(self.heap + 0x100000, self.heap_size - 0x100000)
        imports = {
            # Reader state logging has no audio output or state change.
            0x19DDB2: self.finish_import,
            0x5D01CC: self.finish_import, 0x5D01EC: self.allocate,
            0x5D045C: self.finish_import, 0x5D047C: self.finish_import,
            0x5D04DC: self.divide, 0x5D135C: self.reallocate,
        }
        for address in (0x5D04CC, 0x5D051C, 0x5D054C, 0x5D055C, 0x5D05CC, 0x5D09EC):
            imports[address] = NativeGater.math
        for address, bridge in imports.items():
            arm.hook_add(UC_HOOK_CODE, bridge, begin=address, end=address)

    @staticmethod
    def finish_import(cpu, *_):
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def reserve(self, length):
        pointer = self.allocation
        self.allocation += (length + 15) & ~15
        assert self.allocation <= self.heap + self.heap_size
        self.sizes[pointer] = length
        return pointer

    def allocate(self, cpu, *_):
        cpu.reg_write(regs[0], self.reserve(cpu.reg_read(regs[0])))
        self.finish_import(cpu)

    def reallocate(self, cpu, *_):
        old, length = (cpu.reg_read(reg) for reg in regs[:2])
        pointer = self.reserve(length)
        cpu.mem_write(pointer, bytes(cpu.mem_read(old, min(self.sizes[old], length))))
        cpu.reg_write(regs[0], pointer)
        self.finish_import(cpu)

    def divide(self, cpu, *_):
        a, b = unpack("<ii", pack("<II", *(cpu.reg_read(reg) for reg in regs[:2])))
        quotient = abs(a) // abs(b)
        cpu.reg_write(regs[0], quotient if (a < 0) == (b < 0) else -quotient & 0xFFFFFFFF)
        self.finish_import(cpu)

    def start(self, x, y, bar, anchor=0):
        self.allocation = self.heap
        self.sizes = {}
        arm.mem_write(self.effect, bytes(0x100))
        self.call(0x19BFA0, self.effect, count=1_000_000)
        assert get(self.effect)[0] == 0x7A2C44
        # Apply the three flags from the type-21 factory branch.
        for offset in (0xCC, 0xE0, 0xEF):
            arm.mem_write(self.effect + offset, b"\1")
        low, high = unpack("<II", pack("<d", bar))
        put(stack, high)
        self.call(0x19C9B4, self.effect, anchor & 0xFFFFFFFF, anchor >> 32, low)
        self.pad(x, y)

    def pad(self, x, y):
        self.call(0x19C6EC, self.effect, float_word(x), float_word(y))

    def enable(self, enabled):
        self.call(0x19C48A, self.effect, int(enabled), count=1_000_000)

    def render(self, position, left, right):
        frames = len(left)
        arm.mem_write(self.left, pack(f"<{frames}i", *left))
        arm.mem_write(self.right, pack(f"<{frames}i", *right))
        put(stack, self.right, frames, 0)
        self.call(0x19CBDC, self.effect, position & 0xFFFFFFFF, position >> 32, self.left, count=3500 * frames)
        return tuple(unpack(f"<{frames}i", arm.mem_read(address, frames * 4)) for address in (self.left, self.right))


def check_periods(effect):
    points = [0, 1] + [(index + 0.5) / 6 for index in range(6)]
    for step in range(1, 6):
        word = float_word(step / 6)
        points.extend(as_float(value) for value in range(word - 1, word + 2))
    for x, tempo in product(points, (30, 120, 163, 300)):
        bar = 44100 * 240 / tempo
        effect.start(x, 0.5, bar)
        band = min(5, int(as_float(float_word(as_float(float_word(x)) * 6))))
        multiplier = 0.5 ** band
        expected = min(264600, max(1600, as_float(float_word(int(bar) * multiplier))))
        assert as_float(get(effect.effect + 0x68)[0]) == multiplier
        assert as_float(get(effect.effect + 0x60)[0]) == expected
    print(f"{len(points) * 4} archived Beatmasher pad and period checks passed.")


def check_capture_and_lift(effect, evidence):
    press, lift, frames = 1024, 4352, 6656
    left = [32 * (index + 1) for index in range(frames)]
    right = [-1048576] * frames
    for amount in (0, 0.3, 0.5, 1):
        effect.start(1, amount, 88200)
        rendered_l, rendered_r = [], []
        for block in range(0, frames, 256):
            if block in (press, lift):
                effect.enable(block == press)
            l, r = effect.render(block, left[block:block + 256], right[block:block + 256])
            rendered_l.extend(l)
            rendered_r.extend(r)
        assert rendered_l[:press] == left[:press]
        assert rendered_l[4840:] == left[4840:]
        assert rendered_r[4840:] == right[4840:]
        if amount == 0:
            assert rendered_l == left and rendered_r == right
        else:
            for position in range(3328, 3584):
                captured = position - 2756
                assert captured < press
                expected = left[position] * (1 - amount) + left[captured] * amount
                assert abs(rendered_l[position] - expected) <= 8
            assert left[lift] - rendered_l[lift] > 10000
        if evidence:
            with (evidence / f"capture-{amount:g}.s32").open("wb") as file:
                for row in zip(left, right, rendered_l, rendered_r):
                    file.write(pack("<4i", *row))
    print("Four amount and lift replays passed. The settled repeat after touch reads pre-touch audio.")


if __name__ == "__main__":
    evidence = Path(argv[2]) if len(argv) > 2 else None
    if evidence:
        evidence.mkdir(exist_ok=True, parents=True)
    beatmasher = NativeBeatmasher()
    check_periods(beatmasher)
    check_capture_and_lift(beatmasher, evidence)
