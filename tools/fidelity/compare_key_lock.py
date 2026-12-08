"""Compare the TDJ1 deck stretch wrapper and GenErik Key Lock on shared PCM."""

import argparse
import ctypes as C
import json
from math import ceil, cos, exp2, floor, isfinite, log, pi, sin, sqrt
from struct import pack, unpack

from arm_hotcue_launch import arm, get, put, regs, root, sentinel, stack
from arm_key_lock_accelerate import Accelerate
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_SP


RATE = 44100
BLOCK = 512
BLOCKS = 50
SOURCE_FRAMES = 122880
CHUNK = 20
TONES = (440, 997)
HEAP = 0x1200000
HEAP_LENGTH = 0x2000000
WRAPPER = root + 0x2000
READER = root + 0x3000
CHUNK_POINTER = root + 0x3010
SPEED_POINTER = root + 0x3020


def float_word(value):
    return unpack("<I", pack("<f", value))[0]


def word_float(word):
    return unpack("<f", pack("<I", word))[0]


def long_word(low, high):
    return unpack("<q", pack("<II", low, high))[0]


def double_to_long(low, high, *_):
    value, = unpack("<d", pack("<II", low, high))
    return unpack("<II", pack("<q", int(value)))


def ceil_double(low, high, *_):
    value, = unpack("<d", pack("<II", low, high))
    return unpack("<II", pack("<d", ceil(value)))


def unary_float(fn):
    return lambda value, *_: float_word(fn(word_float(value)))


def divide(left, right, *_):
    a, b = unpack("<ii", pack("<II", left, right))
    return int(a / b)


def remainder(left, right, *_):
    a, b = unpack("<ii", pack("<II", left, right))
    return a - divide(left, right) * b


class ArchiveStretch:
    def __init__(self, pcm):
        arm.mem_map(HEAP, HEAP_LENGTH)
        arm.mem_map(0x800000, 0x300000)
        put(0x798020, root + 0x3FF0)
        put(root + 0x3FF0, 0xA541C319)
        self.pcm = pcm
        self.cursor = HEAP
        self.read_head = 0
        self.reads = []
        self.accelerate = Accelerate()
        self.imports = {
            0x5D045C: self.runtime_noop,
            0x5D047C: self.runtime_noop,
            0x5D04DC: divide,
            0x5D050C: double_to_long,
            0x5D05DC: remainder,
            0x5D07CC: ceil_double,
            0x5D07DC: unary_float(ceil),
            0x5D083C: unary_float(cos),
            0x5D09FC: unary_float(exp2),
            0x5D0A9C: unary_float(floor),
            0x5D0E3C: unary_float(log),
            0x5D0F4C: self.allocate,
            0x5D0F7C: self.copy,
            0x5D0F8C: self.copy,
            0x5D0F9C: self.clear,
            0x5D0FAC: self.pattern16,
            0x5D14FC: unary_float(sin),
            0x19A908: self.seek,
            0x19A946: self.read,
            0x331784: self.runtime_noop,
            0x3317D6: self.runtime_noop,
            0x3317E6: self.runtime_noop,
        }
        arm.hook_add(UC_HOOK_CODE, self.invoke, begin=0x5D0000, end=0x5D193C)
        for address in (0x19A908, 0x19A946, 0x331784, 0x3317D6, 0x3317E6):
            arm.hook_add(UC_HOOK_CODE, self.invoke, begin=address, end=address)

    def invoke(self, cpu, address, _size, _unused):
        callback = self.imports.get(address)
        if callback is None:
            raise RuntimeError(f"Unbridged import {address:#x} at {cpu.reg_read(UC_ARM_REG_LR):#x}")
        result = callback(*(cpu.reg_read(reg) for reg in regs))
        if result is not None:
            for reg, word in zip(regs, result if isinstance(result, tuple) else (result,)):
                cpu.reg_write(reg, word & 0xFFFFFFFF)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def allocate(self, size, *_):
        address = self.cursor
        self.cursor += (size + 63) & ~63
        assert self.cursor <= HEAP + HEAP_LENGTH
        return address

    @staticmethod
    def runtime_noop(*_):
        pass  # Skip unwind registration and profiling counters.

    @staticmethod
    def copy(destination, source, count, _unused):
        arm.mem_write(destination, bytes(arm.mem_read(source, count)))
        return destination

    @staticmethod
    def clear(destination, value, count, _unused):
        arm.mem_write(destination, bytes((value & 255,)) * count)
        return destination

    @staticmethod
    def pattern16(destination, source, count, _unused):
        pattern = bytes(arm.mem_read(source, 16))
        arm.mem_write(destination, (pattern * ((count + 15) // 16))[:count])

    def seek(self, reader, low, high, _unused):
        assert reader == READER
        self.read_head = long_word(low, high)

    def read(self, reader, destination, low, high):
        count = long_word(low, high)
        begin = self.read_head
        end = begin + count
        assert reader == READER and 0 < count <= 11000 and 0 <= begin < end <= SOURCE_FRAMES
        self.reads.append((begin, count))
        arm.mem_write(destination, self.pcm[begin * 4:end * 4])
        self.read_head = end
        return count, 0

    @staticmethod
    def call(address, *args, stack_args=()):
        for reg, word in zip(regs, (*args, 0, 0, 0, 0)):
            arm.reg_write(reg, word)
        put(stack, *stack_args, 0, 0, 0, 0)
        arm.reg_write(UC_ARM_REG_SP, stack)
        arm.reg_write(UC_ARM_REG_LR, sentinel | 1)
        arm.emu_start(address | 1, sentinel, count=150_000_000)
        assert arm.reg_read(UC_ARM_REG_PC) == sentinel, f"Instruction limit at {address:#x}"

    def render(self, speed, chunk=CHUNK, blocks=BLOCKS):
        arm.mem_write(WRAPPER, bytes(0x50))
        put(CHUNK_POINTER, chunk)
        put(SPEED_POINTER, float_word(speed))
        self.reads.clear()
        self.call(0x18C4EC, WRAPPER)
        handle, = get(WRAPPER + 0x30)
        assert get(handle)[0] == 0x7A6528
        self.call(0x18C5AE, WRAPPER, READER, CHUNK_POINTER, SPEED_POINTER)
        preroll = self.reads.copy()
        buffers = [self.allocate(BLOCK * 4) for _ in TONES]
        channels = [[], []]
        for _ in range(blocks):
            self.call(0x18CB0E, WRAPPER, READER, *buffers, stack_args=(BLOCK, 0, float_word(speed), 0, 0, 0))
            for channel, address in zip(channels, buffers):
                samples = unpack(f"<{BLOCK}i", arm.mem_read(address, BLOCK * 4))
                channel.extend(sample / (32768 * 512) for sample in samples)
        return channels, {
            "fft_frames": get(handle + 0x468)[0],
            "lookahead_frames": get(handle + 0x488)[0],
            "preroll_source_reads": preroll,
        }


def render_gen(dylib, pcm, speed, source_start, enabled, blocks=BLOCKS):
    library = C.CDLL(dylib)
    pointer = C.POINTER(C.c_float)
    library.tdj_keylock_create.argtypes = [C.c_double]
    library.tdj_keylock_create.restype = C.c_void_p
    library.tdj_keylock_destroy.argtypes = [C.c_void_p]
    library.tdj_keylock_sample.argtypes = [
        C.c_void_p, pointer, C.c_uint64, C.c_double, C.c_double, C.c_double, C.c_bool, pointer, pointer,
    ]
    slots = [C.c_float(), C.c_float()]
    outputs = [C.byref(sample) for sample in slots]
    channels = [[], []]
    processor = library.tdj_keylock_create(RATE)
    assert processor
    try:
        for frame in range(BLOCK * blocks):
            library.tdj_keylock_sample(
                processor, pcm, SOURCE_FRAMES, RATE, source_start + frame * speed, speed, enabled, *outputs,
            )
            for channel, sample in zip(channels, slots):
                channel.append(sample.value)
    finally:
        library.tdj_keylock_destroy(processor)
    return channels


def metrics(channels):
    results = []
    for samples in channels:
        assert all(isfinite(sample) for sample in samples)
        first = samples[:BLOCK]
        settled = samples[8192:]
        crossings = [i - b / (b - a) for i, (a, b) in enumerate(zip(settled, settled[1:]), 1) if a < 0 <= b]
        results.append({
            "pitch_hz": (len(crossings) - 1) * RATE / (crossings[-1] - crossings[0]),
            "first_block_rms": sqrt(sum(sample ** 2 for sample in first) / len(first)),
            "settled_rms": sqrt(sum(sample ** 2 for sample in settled) / len(settled)),
        })
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", help="TDJ1 1.6.8.67 ARMv7 executable")
    parser.add_argument("gen_key_lock", help="Compiled GenErik Key Lock dylib")
    args = parser.parse_args()
    source = [round(amplitude * sin(2 * pi * frequency * frame / RATE))
              for frame in range(SOURCE_FRAMES) for frequency, amplitude in zip(TONES, (8192, 4096))]
    archive = ArchiveStretch(pack(f"<{len(source)}h", *source))
    host_pcm = (C.c_float * len(source))(*(sample / 32768 for sample in source))
    results = []
    try:
        for ratio in (0.6, 0.8, 1.25, 1.4):
            speed = word_float(float_word(ratio))
            rendered, setup = archive.render(speed)
            position = setup["preroll_source_reads"][0][0]
            assert position == int(CHUNK * 2200 * speed)
            results.append({
                "speed": ratio,
                "start_source_frame": position,
                "archive_setup": setup,
                "archive_channels": metrics(rendered),
                "gen_key_lock_channels": metrics(render_gen(args.gen_key_lock, host_pcm, speed, position, True)),
                "gen_varispeed_channels": metrics(render_gen(args.gen_key_lock, host_pcm, speed, position, False)),
            })
    finally:
        archive.accelerate.close()
    print(json.dumps({"sample_rate": RATE, "channel_tones_hz": TONES, "cases": results}, indent=2))
    for case in results:
        assert case["archive_setup"]["fft_frames"] == 4096, case
        lookahead = case["archive_setup"]["lookahead_frames"]
        expected_lookahead = 2048 if 0.7 < case["speed"] < 1.3 else 1024
        assert lookahead == expected_lookahead, case
        for expected, archive_metrics, gen_metrics, dry_metrics in zip(
            TONES, case["archive_channels"], case["gen_key_lock_channels"], case["gen_varispeed_channels"],
        ):
            for wet in (archive_metrics, gen_metrics):
                assert abs(wet["pitch_hz"] / expected - 1) < 0.005, case
                assert wet["first_block_rms"] > 0, case
            assert abs(gen_metrics["settled_rms"] / archive_metrics["settled_rms"] - 1) < 0.01, case
            assert abs(dry_metrics["pitch_hz"] / expected - case["speed"]) < 0.001, case


if __name__ == "__main__":
    main()
