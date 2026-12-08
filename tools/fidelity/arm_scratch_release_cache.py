"""Replay TDJ1 scratch lift through queued source preparation and replacement voice reads."""

import json
from struct import pack, unpack

from arm_hotcue_launch import arm, beat, deck, entries, get, message, pair, put, regs, root, voice, voices
from arm_key_lock_cache import CHUNK_FRAMES, OVERLAP_FRAMES
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC


CONTROLLER = root + 0x8200
CLOCK = root + 0x8100
REPLY = root + 0x8500
SOURCE = 7
BLOCK = 128
TAG = 123456
SCRATCH_ID = 4
LIFT_MESSAGE = 0x93


def words(value):
    return unpack("<II", pack("<q", value))


def divide(low, high, divisor_low, divisor_high):
    value, divisor = pair(low, high), pair(divisor_low, divisor_high)
    quotient = abs(value) // abs(divisor)
    return words(-quotient if (value < 0) != (divisor < 0) else quotient)


def from_double(low, high):
    return unpack("<d", pack("<II", low, high))[0]


def double_words(value):
    return unpack("<II", pack("<d", value))


def increment(address, *_):
    value = (get(address)[0] + 1) & 0xFFFFFFFF
    put(address, value)
    return value


class ScratchRelease:
    stereo_pcm = False

    def __init__(self, archive):
        self.archive = archive
        self.requests = []
        self.contact_id = SCRATCH_ID + 1
        self.bridges = {
            0x32D72E: lambda address, *_: get(address)[0],
            0x32D736: self.contact,
            0x32DC90: self.seek_offset,
            0x32D996: self.scratch_motion,
            0x176C00: lambda out, _, low, high: put(out, *words(round(pair(low, high) * beat / 5_000_000))),
            0x176368: lambda out, _, low, high: put(out, *words(round(pair(low, high) * 5_000_000 / beat))),
            0x191574: self.source_metadata,
            0x191480: self.source_state,
            0x1947EC: lambda renderer, *_: put(renderer + 0x48, self.media, self.state),
            0x33164A: lambda *_: 0,
            0x193674: lambda *_: 0,
        }
        # Bridge message objects, UI notifications and profile counters.
        for address in (0x3A1280, 0x3A214C, 0x3A13FC, 0x3A1752, 0x3317D6, 0x179524, 0x19120C,
                        0x17DC78, 0x17E498, 0x32D732, 0x32D2FA, 0xFB348, 0x3A136A):
            self.bridges[address] = archive.runtime_noop
        for address in (*self.bridges, 0x189378):
            arm.hook_add(UC_HOOK_CODE, self.bridge, begin=address, end=address)
        archive.imports.update({
            0x5D03DC: increment,
            0x5D04CC: divide,
            0x5D04FC: lambda lo, hi, *_: double_words(10 ** from_double(lo, hi)),
            0x5D051C: lambda value, *_: words(int(word_float(value))),
            0x5D054C: lambda lo, hi, *_: double_words(pair(lo, hi)),
            0x5D055C: lambda lo, hi, *_: float_word(pair(lo, hi)),
            0x5D10FC: lambda *_: 0,  # Emulate signalling a paused source worker.
        })

    def bridge(self, cpu, address, _size, _unused):
        args = tuple(cpu.reg_read(reg) for reg in regs)
        if address == 0x189378:
            source, low, high, rate, _, kind = get(args[1], 6)
            self.requests.append((source, pair(low, high), rate, kind))
            return
        result = self.bridges[address](*args)
        if result is not None:
            cpu.reg_write(regs[0], result)
        cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def contact(self, _, field, output, _unused):
        assert field == 0x35
        put(output, self.contact_id)
        return 1

    @staticmethod
    def seek_offset(_, field, output, _unused):
        assert field == 0x1A
        put(output, 4_000_000, 0)
        return 1

    @staticmethod
    def scratch_motion(_, field, output, _unused):
        assert field == 0x2D
        put(output, 0)
        return 1

    def source_metadata(self, _source, index, output, _unused):
        caller = arm.reg_read(UC_ARM_REG_LR)
        put(output, self.media if caller in (0x18F567, 0x18F5E7) else self.sound)
        return int(index == 0)

    def source_state(self, _source, index, output, _unused):
        put(output, self.state, self.media)
        return int(index == 0)

    def install(self, speed, key_lock):
        allocate = self.archive.allocate
        arm.mem_write(root, bytes(0x9000))
        self.requests.clear()
        self.caches = [allocate(0x31000) for _ in range(3)]
        for cache in self.caches[:2]:
            put(cache + SOURCE * 60 + 0x24, 1024)
        router = allocate(0x80)
        put(router, *self.caches)
        put(0x798400, router)
        self.media, self.sound = (allocate(0x80) for _ in range(2))
        put(self.media + 0x24, SOURCE)
        arm.mem_write(self.media + 0x4C, b"\1")
        for obj in (self.media, self.sound):
            put(obj + 0x28, 2)
            put(obj + 0x50, RATE, 0, 0, 300000, 0)
        put(self.sound + 8, 0, 0xFFFFFFFF, 0, 0xFFFFFFFF)
        engine = allocate(0x6D00)
        self.renderer = allocate(0x500)
        self.state = allocate(0x4400)
        self.output = [allocate(BLOCK * 4) for _ in range(2)]
        put(engine + 0x18, self.renderer)
        self.archive.call(0x18DBDE, self.renderer + 0x78)
        put(engine + 0x418, self.sound)
        put(engine + 0xC1C, self.media)

        put(CONTROLLER, deck)
        put(CONTROLLER + 0x20, 4_000_000, 0)
        put(CONTROLLER + 0xA8, SCRATCH_ID)
        put(deck, 0x7A2B70, CLOCK)
        put(deck + 0x30, voices, voices + 4)
        arm.mem_write(deck + 0xC1, b"\1")
        put(voices, voice)
        put(voice + 4, 1, 0)
        put(voice + 0xFC, float_word(1))
        put(voice + 0x104, 17)
        put(voice + 0x124, float_word(speed))
        put(voice + 0x1C4, CLOCK, engine)
        for offset, value in ((0x4C, 1), (0x100, 1), (0x168, key_lock)):
            arm.mem_write(voice + offset, bytes((value,)))
        put(CLOCK + 0x10, float_word(120))
        put(CLOCK + 0x24, 44100, 0)
        put(entries, CLOCK, 4 * beat, 0)
        put(message, LIFT_MESSAGE)

    def lift(self):
        self.archive.call(0x2C268, CONTROLLER, message, entries, REPLY)
        pending = get(self.caches[0] + 0x30C30, 2)
        assert pending == (0, len(self.requests)), (pending, self.requests)
        return [[source, frame, word_float(speed), kind] for source, frame, speed, kind in self.requests]

    def cache_block(self, index, chunk, speed, tag):
        cache = self.caches[index]
        slot = get(cache + 0x30B94)[0]
        record = cache + 0x25000 + slot * 0x30
        length = CHUNK_FRAMES if speed == 1 else CHUNK_FRAMES + OVERLAP_FRAMES
        data = self.archive.allocate(length * 4)
        arm.mem_write(data, pack("<i", tag) * length)
        right = self.archive.allocate(length * 4) if self.stereo_pcm else data
        put(record, 1, SOURCE, data, right, chunk)
        put(record + 0x1C, length, 0)
        put(record + 0x28, float_word(speed))
        put(cache + 0x30B94, slot + 1)

    def callback(self):
        before = pair(*get(self.renderer + 0xC, 2))
        for channel in self.output:
            put(channel, *([0x33333333] * BLOCK))
        self.archive.call(0x195284, self.renderer, 0, 0, BLOCK, stack_args=(0, *self.output, 0, 0, BLOCK, 0))
        after = pair(*get(self.renderer + 0xC, 2))
        left, right = (get(channel, BLOCK) for channel in self.output)
        assert after == before + BLOCK and left == right, (before, after, left[:4], right[:4])
        assert max(left) <= TAG
        return {"position": before, "next_position": after, "first_sample": left[0], "last_sample": left[-1],
                "audible_frames": sum(sample > 0 for sample in left), "ready": arm.mem_read(self.renderer + 0x4B2, 1)[0]}


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = ScratchRelease(archive)
        cases = []
        for speed, locked, delay, source_start in ((1.25, 1, 0, 28021), (1.25, 1, 2, 28021),
                                                   (0.8, 1, 2, 43784), (1.25, 0, 0, 35078)):
            replay.install(speed, locked)
            requests = replay.lift()
            expected_rate = word_float(float_word(speed)) if locked else 1
            assert requests == [[SOURCE, 35280, 1, 5], [SOURCE, source_start, expected_rate, 3]], requests
            record = {"speed": speed, "key_lock": bool(locked), "initial_requests": requests}
            if locked:
                assert pair(*get(replay.renderer + 0xC, 2)) == source_start
                replay.cache_block(0, source_start // CHUNK_FRAMES, 1, TAG // 2)
                blocks = [replay.callback() for _ in range(delay)]
                assert all(block["audible_frames"] == 0 and not block["ready"] for block in blocks)
                start = (source_start + delay * BLOCK) // CHUNK_FRAMES
                replay.cache_block(1, start, speed, TAG)
                replay.cache_block(1, start + 1, speed, TAG)
                ready = [replay.callback() for _ in range(3)]
                assert ready[0]["position"] == source_start + delay * BLOCK
                assert all(block["ready"] for block in ready)
                assert ready[0]["first_sample"] == 0 < ready[0]["last_sample"] < TAG // 2
                assert ready[1]["first_sample"] > ready[0]["last_sample"]
                assert ready[2]["audible_frames"] == BLOCK and ready[2]["first_sample"] > TAG * 0.99
                record["cold_blocks"] = blocks
                record["ready_blocks"] = ready
            cases.append(record)
        replay.install(1.25, 1)
        replay.contact_id = SCRATCH_ID
        assert not replay.lift()
        print(json.dumps({"block_frames": BLOCK, "cases": cases, "unchanged_contact_suppressed": True}, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
