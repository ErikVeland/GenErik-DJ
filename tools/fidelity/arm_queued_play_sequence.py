"""Run successive TDJ1 Play presses on one archived deck and audio voice."""
from itertools import product
import json
from struct import unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_R2, UC_ARM_REG_R3, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, entries, get, pair, peer, put, root, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_scratch_release_cache import CLOCK, TAG, words
from arm_scratch_release_mix import ScratchMix
from compare_key_lock import ArchiveStretch, RATE, float_word


FRAMES_PER_BEAT = RATE // 2


class QueuedPlay(ScratchMix):
    def __init__(self, archive):
        super().__init__(archive)
        self.calls = []
        self.bridges.update({
            0x33164A: lambda *_: int(arm.reg_read(UC_ARM_REG_LR) == 0x181389),
            0x17E498: lambda current, *_: get(current + 8)[0],
            0x4CDD0: lambda _, output, *args: put(output, *get(root + 0x804, 2)),
            0x40A58: lambda _root, target, *_: int(get(target)[0] == 1),
            0x43C5C: lambda *_: 0,
            0x20C088: archive.runtime_noop,
            0x17C5EC: archive.runtime_noop,
        })
        for address in (0x4CDD0, 0x40A58, 0x43C5C, 0x20C088, 0x17C5EC):
            arm.hook_add(UC_HOOK_CODE, self.bridge, begin=address, end=address)
        for address in (0x181338, 0x1791E0, 0x1806EC):
            arm.hook_add(UC_HOOK_CODE, self.trace, begin=address, end=address)

    def trace(self, cpu, address, _size, _data):
        if address == 0x1791E0:
            sp = cpu.reg_read(UC_ARM_REG_SP)
            self.calls.append(["voice-start", pair(cpu.reg_read(UC_ARM_REG_R2), cpu.reg_read(UC_ARM_REG_R3)),
                               pair(*get(sp, 2))])
        else:
            self.calls.append(["schedule" if address == 0x181338 else "stop"])

    def run(self, size, intervening_blocks, source, *, stop=None):
        self.install(1, 0)
        self.calls.clear()
        allocate = self.archive.allocate
        engine = get(voice + 0x1C8)[0]
        clock = root + 0xA98
        origin = RATE
        phase = beat // 2
        boundary = origin + round(FRAMES_PER_BEAT / 2)
        if stop is not None:
            intervening_blocks = (boundary - origin + 512 + size - 1) // size
        elif intervening_blocks is None:
            intervening_blocks = (boundary - origin - 512) // size
        put(root + 0x804, phase, 0)
        put(clock, origin, 0, phase, 0, float_word(120))
        put(clock + 0x24, origin, 0)
        put(CLOCK, origin, 0, phase, 0, float_word(120))
        put(CLOCK + 0x24, origin, 0)
        put(engine, clock)
        other_renderer = allocate(0x500)
        put(engine + 0x1C, other_renderer)
        put(engine + 0x6C34, 17)
        for renderer in (self.renderer, other_renderer):
            self.archive.call(0x194030, renderer, 2)
            put(renderer + 0x134, 1 << 24)
            put(renderer + 0x160, 1 << 24)
        put(root + 0x7F4, entries, entries + 8)
        put(entries, entries + 0x20, entries + 0x40)
        put(entries + 0x20, deck)
        put(entries + 0x40, peer)
        put(deck + 8, 1)
        put(peer, 0x7A2B70)
        put(peer + 8, 2, 1)
        put(deck + 0x3C, *words(source), *words(round(5_000_000 * source / beat)))
        arm.mem_write(deck + 0x14, b"\1")
        arm.mem_write(deck + 0xC1, b"\0")
        for offset in (0x4C, 0x100, 0x10C):
            arm.mem_write(voice + offset, b"\0")
        arm.mem_write(peer + 0xC3, b"\1")

        context = allocate(0x200)
        pcm, right, scratch_l, scratch_r = (allocate(4096 * 4) for _ in range(4))
        put(context, scratch_l, scratch_r, scratch_l, scratch_r)
        put(context + 0x10, 0x1000, 0, pcm, right)
        put(context + 0x20, size, 0)
        put(context + 0x30, pcm, right, engine + 0x1C20, engine + 0x3C20)
        put(context + 0x44, float_word(1), 1, float_word(1), float_word(1))

        def render(frame):
            put(context + 0x28, *words(frame))
            for buffer in (pcm, right, scratch_l, scratch_r):
                arm.mem_write(buffer, bytes(size * 4))
            for renderer in (self.renderer, other_renderer):
                self.archive.call(0x194C40, renderer, context)
            return unpack(f"<{size}i", arm.mem_read(pcm, size * 4))

        def flags():
            return list(arm.mem_read(deck + 0xBC, 1) + arm.mem_read(deck + 0xC1, 3)
                        + arm.mem_read(voice + 0x4C, 1))

        self.archive.call(0x4CED8, root, 1)
        first, self.calls[:] = self.calls[:], []
        first_flags = flags()
        assert first == [["schedule"], ["voice-start", beat, beat]], first
        assert first_flags[:4] == [0, 1, 0, 0], first_flags
        chunk = FRAMES_PER_BEAT // CHUNK_FRAMES
        for index in range(chunk - 2, chunk + 4):
            self.cache_block(0, index, 1, TAG)
        audio_before = [value for block in range(intervening_blocks) for value in render(origin + block * size)]
        second_frame = origin + intervening_blocks * size
        second_phase = phase + round(intervening_blocks * size * beat / FRAMES_PER_BEAT)
        put(root + 0x804, *words(second_phase))
        put(CLOCK + 0x24, *words(second_frame))
        put(clock + 0x24, *words(second_frame))
        if stop is not None:
            assert any(audio_before[-size:])
            if stop:
                arm.mem_write(deck + 0xBC, b"\1")
                self.archive.call(0x4CED8, root, 1)
                self.archive.call(0x181928, deck, clock, *words(second_phase))
                assert self.calls == [["stop"]] and flags() == [0] * 5
            return [value for frame in range(second_frame, second_frame + 512, size) for value in render(frame)]

        assert not any(audio_before), audio_before
        self.archive.call(0x17F468, deck, clock, root + 0x8800)
        self.archive.call(0x4CED8, root, 1)
        second, self.calls[:] = self.calls[:], []
        assert second == first, (first, second, flags())
        audio_after = [value for frame in range(second_frame, boundary + size * 3, size) for value in render(frame)]
        audible_frame = second_frame + next(i for i, value in enumerate(audio_after) if value)
        assert boundary - audible_frame in (254, 255), (size, boundary, audible_frame)
        return {"callback": size, "blocks_before_second_press": intervening_blocks,
                "cue": source, "first": first, "first_flags": first_flags,
                "second": second, "second_flags": flags(), "nonzero_after_second": sum(value != 0 for value in audio_after),
                "deadline": boundary, "initial_audible_frame": audible_frame}


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = QueuedPlay(archive)
        print(json.dumps([replay.run(*case) for case in product((64, 128, 512), (0, 1, 4, None), (4800, 5000))], indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
