"""Mix the archived outgoing scratch voice and its Key Lock replacement."""

from itertools import groupby
import json
from math import cos, exp2, log, sin
from struct import pack, unpack

from arm_hotcue_launch import arm, get, pair, put, regs, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_scratch_release_cache import BLOCK, TAG, ScratchRelease, double_words, from_double
from compare_key_lock import ArchiveStretch, RATE, float_word
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP


def log_double(low, high, *_):
    value = from_double(low, high)
    if value == 0:
        return double_words(float("-inf"))
    return double_words(log(value))


def sincos_double(destination, low, high, _unused):
    value = from_double(low, high)
    arm.mem_write(destination, pack("<dd", sin(value), cos(value)))


def double_at(address):
    return from_double(*get(address, 2))


def v_dsp(cpu, address, _size, _unused):
    a, a_stride, b, b_stride = (cpu.reg_read(reg) for reg in regs)
    sp = cpu.reg_read(UC_ARM_REG_SP)
    if address == 0x5CE52C:
        destination, step, rows, columns, inner = get(sp, 5)
        assert 0 < rows * columns * inner <= 1024
        for row in range(rows):
            for column in range(columns):
                value = sum(double_at(a + (row * inner + i) * a_stride * 8) *
                            double_at(b + (i * columns + column) * b_stride * 8) for i in range(inner))
                put(destination + (row * columns + column) * step * 8, *double_words(value))
    else:
        destination, length = get(sp, 2)
        assert 0 < length <= 1024
        value = sum(double_at(a + i * a_stride * 8) * double_at(b + i * b_stride * 8) for i in range(length))
        put(destination, *double_words(value))
    cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))


class ScratchMix(ScratchRelease):
    def __init__(self, archive):
        super().__init__(archive)
        archive.imports.update({
            0x5D01DC: archive.allocate,
            0x5D01EC: archive.allocate,
            0x5D05EC: sincos_double,
            0x5D09EC: lambda low, high, *_: double_words(exp2(from_double(low, high))),
            0x5D0E0C: log_double,
        })
        for address in (0x5CE52C, 0x5CE4AC):  # vDSP_mmulD and vDSP_dotprD
            arm.hook_add(UC_HOOK_CODE, v_dsp, begin=address, end=address)

    def run(self, delay):
        self.install(1.25, 1)
        allocate = self.archive.allocate
        outgoing, incoming = self.renderer, allocate(0x500)
        for renderer in (outgoing, incoming):
            self.archive.call(0x194030, renderer, 2)
        engine = get(voice + 0x1C8)[0]
        put(engine, get(voice + 0x1C4)[0])
        put(engine + 0x1C, incoming)
        put(engine + 0x6C34, 17)
        arm.mem_write(voice + 0x100, b"\0")
        self.archive.call(0x17B980, voice, 8_000_000, 0, 0, stack_args=(float_word(120), 0, 0, 0, 0, 0))
        assert get(outgoing + 0x1C0)[0] == 17
        self.requests.clear()
        put(self.caches[0] + 0x30C30, 0, 0)
        assert self.lift() == [[7, 35280, 1, 5], [7, 28021, 1.25, 3]]
        assert get(incoming + 0x1C0)[0] == 18
        boundary = pair(*get(incoming + 0x190, 2))
        assert pair(*get(outgoing + 0x198, 2)) == boundary == 88456

        context = allocate(0x200)
        left, right, scratch_left, scratch_right = (allocate(4096 * 4) for _ in range(4))
        put(context, scratch_left, scratch_right, scratch_left, scratch_right)
        put(context + 0x10, 0x1000, 0, left, right)
        put(context + 0x20, BLOCK, 0)
        put(context + 0x30, left, right, allocate(8), allocate(8))
        put(context + 0x44, float_word(1), 1, float_word(1))
        for renderer in (outgoing, incoming):
            put(renderer + 0x134, 1 << 24)
            put(renderer + 0x160, 1 << 24)
        for chunk in range(12, 18):
            self.cache_block(0, chunk, 1, TAG // 2)

        mixed = []
        per_block = []
        for block in range(-4, 8):
            if block == delay:
                chunk = pair(*get(incoming + 0xC, 2)) // CHUNK_FRAMES
                for offset in range(3):
                    self.cache_block(1, chunk + offset, 1.25, TAG)
            put(context + 0x28, boundary + block * BLOCK, 0)
            for buffer in (left, right, scratch_left, scratch_right):
                arm.mem_write(buffer, bytes(BLOCK * 4))
            self.archive.call(0x194C40, outgoing, context)
            scratch = unpack(f"<{BLOCK}i", arm.mem_read(left, BLOCK * 4))
            self.archive.call(0x194C40, incoming, context)
            output = unpack(f"<{BLOCK}i", arm.mem_read(left, BLOCK * 4))
            assert output == unpack(f"<{BLOCK}i", arm.mem_read(right, BLOCK * 4))
            if block >= 0:
                mixed.extend(output)
                per_block.append({"clock": boundary + block * BLOCK, "outgoing_nonzero": sum(x != 0 for x in scratch),
                                  "incoming_nonzero": sum(a != b for a, b in zip(scratch, output)),
                                  "min": min(output), "max": max(output)})
        assert [block["outgoing_nonzero"] for block in per_block] == [BLOCK, BLOCK] + [0] * 6
        assert not any(block["incoming_nonzero"] for block in per_block[:delay])
        assert per_block[delay]["incoming_nonzero"] == BLOCK - 1
        assert per_block[-1]["min"] > TAG * 0.99
        gap = max((sum(1 for _ in run) for silence, run in groupby(mixed, lambda frame: frame == 0) if silence), default=0)
        return {"ready_after_callbacks": delay, "longest_zero_run_frames": gap, "blocks": per_block}


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = ScratchMix(archive)
        cases = [replay.run(delay) for delay in range(5)]
        gaps = [case["longest_zero_run_frames"] for case in cases]
        assert gaps == [0, 0, 1, 129, 257], gaps
        print(json.dumps({"sample_rate": RATE, "block_frames": BLOCK, "cases": cases}, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
