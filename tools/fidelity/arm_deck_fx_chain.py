"""Check TDJ1's stereo deck processing order with tagged effect slots."""

from itertools import product

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_deck_trim import DeckTrim
from arm_hotcue_launch import arm, get, put, regs, root, stack


class DeckFXChain(DeckTrim):
    effects = tuple(range(root + 0x8000, root + 0x8500, 0x100))
    vtable, active, render_effect = range(root + 0x8500, root + 0x8800, 0x100)

    def __init__(self):
        super().__init__()
        put(self.vtable + 0x14, self.render_effect | 1)
        put(self.vtable + 0x1C, self.active | 1)
        for address in (self.active, self.render_effect):
            arm.hook_add(UC_HOOK_CODE, self.tag, begin=address, end=address)
        self.calls = []

    def tag(self, cpu, address, _size, _data):
        effect, _, _, left = (cpu.reg_read(register) for register in regs)
        slot = self.effects.index(effect)
        if address == self.active:
            cpu.reg_write(regs[0], 1)
        else:
            right, frames, upper = get(cpu.reg_read(UC_ARM_REG_SP), 3)
            assert (left, right, upper) == (self.left, self.right, 0)
            self.calls.append((slot, frames))
            # Make the transforms noncommutative so the output checks their order too.
            for channel in (left, right):
                put(channel, *(value * 2 + slot + 1 for value in get(channel, frames)))
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def replay(self, slots, gain, frames):
        self.reset()
        assert self.set_trim(gain) == gain
        self.render_trim(frames)
        left, right = self.render_trim(frames)
        arm.mem_write(self.mixer + 0x3C, b"\0")
        for slot in reversed(slots):
            effect = self.effects[slot]
            put(effect, self.vtable)
            arm.mem_write(self.queue, bytes(0x44))
            put(self.queue, 2, effect, 0, slot)
            put(self.mixer + 0x48, 0, 1)
            self.call(0x1719C8, self.mixer)
        self.calls.clear()
        put(self.left, *([self.unity // 8] * frames))
        put(self.right, *([-self.unity // 8] * frames))
        put(stack, 0)
        self.call(0x171C84, self.mixer, 0, 0, frames, count=1000 * frames)
        assert self.calls == [(slot, frames) for slot in slots], self.calls
        for slot in slots:
            left = tuple(value * 2 + slot + 1 for value in left)
            right = tuple(value * 2 + slot + 1 for value in right)
        mask = 0xFFFFFFFF
        assert get(self.left, frames) == tuple(value & mask for value in left)
        assert get(self.right, frames) == tuple(value & mask for value in right)


if __name__ == "__main__":
    replay = DeckFXChain()
    cases = list(product(((0, 1, 2, 3, 4), (1, 3, 4), (0, 2, 4)), (0.5, 1), (64, 128)))
    for slots, gain, frames in cases:
        replay.replay(slots, gain, frames)
    print(f"{len(cases)} stereo renders passed: trim, FX slots 0–2, EQ slot 3, Filter slot 4.")
