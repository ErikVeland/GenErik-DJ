"""Trace TDJ1 stretch-cache hits, continuation and pre-roll on supplied chunk requests."""

from hashlib import sha256
import json
from pathlib import Path
import wave

from compare_key_lock import ArchiveStretch, RATE, READER, SOURCE_FRAMES, arm, float_word, get, put, root
from arm_hotcue_launch import regs
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_SP


CHUNK_FRAMES = 2200
OVERLAP_FRAMES = 255
SLOTS = 40
WRAPPERS = (0x30CAC, 0x30CF8)
REQUEST = root + 0x3050
FIXTURE = Path(__file__).resolve().parents[2] / "Analysis/Traktor-DJ-1x/fixtures/routing-left440-right880.wav"


class CacheReplay:
    def __init__(self, archive):
        self.archive = archive
        self.cache = archive.allocate(0x31000)
        self.records = self.cache + 0x25000
        self.events = []
        for slot in range(SLOTS):
            buffers = [archive.allocate((CHUNK_FRAMES + OVERLAP_FRAMES) * 4) for _ in range(2)]
            put(self.records + slot * 0x30 + 8, *buffers)
        put(self.cache, READER)
        put(self.cache + 0x20, 1)
        put(self.cache + 0x30B80, archive.allocate(CHUNK_FRAMES * 4))
        put(self.cache + 0x30B94, SLOTS)
        put(self.cache + 0x30C28, 1)
        for offset in WRAPPERS:
            archive.call(0x18C4EC, self.cache + offset)
        self.hooks = [arm.hook_add(UC_HOOK_CODE, self.trace, begin=address, end=address)
                      for address in (0x18C5AE, 0x18AEEA, 0x18ADD4)]

    def close(self):
        for hook in self.hooks:
            arm.hook_del(hook)

    def trace(self, cpu, address, _size, _unused):
        a, b, c, _ = (cpu.reg_read(reg) for reg in regs)
        if address == 0x18C5AE:
            self.events.append(("pre-roll", WRAPPERS.index(a - self.cache), get(c)[0]))
        elif address == 0x18AEEA:
            self.events.append(("stretch", WRAPPERS.index(b - self.cache), get(cpu.reg_read(UC_ARM_REG_SP))[0]))
        else:
            self.events.append(("unity", None, c))

    def read(self, chunk, speed, expected):
        self.archive.reads.clear()
        self.events.clear()
        rate = float_word(speed)
        put(REQUEST, 0, chunk, 0, 0, rate, 0, 1, 0, 0)
        self.archive.call(0x18B0CE, self.cache, REQUEST, 0)
        if expected is not None:
            assert self.events == expected, (chunk, speed, self.events)
            assert bool(self.events) == bool(self.archive.reads), (chunk, speed, self.archive.reads)
        channels = self.pcm(chunk, speed)
        assert all(any(channel) for channel in channels)
        prefix = b"".join(channel[:OVERLAP_FRAMES * 4] for channel in channels)
        tail = b"".join(channel[CHUNK_FRAMES * 4:] for channel in channels)
        return {
            "chunk": chunk,
            "speed": speed,
            "events": self.events.copy(),
            "pcm_reads": self.archive.reads.copy(),
            "pcm_sha256": sha256(b"".join(channels)).hexdigest(),
            "prefix_sha256": sha256(prefix).hexdigest(),
            "tail_sha256": sha256(tail).hexdigest() if tail else None,
        }

    def pcm(self, chunk, speed):
        rate = float_word(speed)
        for slot in range(SLOTS):
            record = self.records + slot * 0x30
            if not arm.mem_read(record, 1)[0] or get(record + 0x10)[0] != chunk or get(record + 0x28)[0] != rate:
                continue
            length = CHUNK_FRAMES if speed == 1 else CHUNK_FRAMES + OVERLAP_FRAMES
            assert get(record + 0x1C, 2) == (length, 0)
            return tuple(bytes(arm.mem_read(pointer, length * 4)) for pointer in get(record + 8, 2))
        raise AssertionError(f"Missing cache record for chunk {chunk} at {speed}x")


def main():
    with wave.open(str(FIXTURE), "rb") as source:
        assert (source.getnchannels(), source.getsampwidth(), source.getframerate()) == (2, 2, RATE)
        pcm = source.readframes(SOURCE_FRAMES)
    archive = ArchiveStretch(pcm)
    try:
        replay = CacheReplay(archive)
        cases = [
            replay.read(8, 1.25, [("pre-roll", 0, 8), ("stretch", 0, 8)]),
            replay.read(8, 1, [("unity", None, 8)]),
            replay.read(8, 1.25, []),
            replay.read(9, 1.25, [("stretch", 0, 9)]),
            replay.read(10, 1, [("unity", None, 10)]),
            replay.read(10, 1.25, [("stretch", 0, 10)]),
            replay.read(12, 1.25, [("stretch", 0, 11), ("stretch", 0, 12)]),
            replay.read(35, 1.25, [("pre-roll", 1, 35), ("stretch", 1, 35)]),
            replay.read(10, 1.25, []),
            replay.read(36, 1.25, [("stretch", 1, 36)]),
            replay.read(36, 0.8, [("pre-roll", 0, 36), ("stretch", 0, 36)]),
            replay.read(58, 0.8, [("stretch", 0, chunk) for chunk in range(37, 59)]),
        ]
        assert cases[0]["pcm_sha256"] == cases[2]["pcm_sha256"] != cases[1]["pcm_sha256"]
        assert cases[5]["pcm_sha256"] == cases[8]["pcm_sha256"]
        assert cases[9]["pcm_sha256"] != cases[10]["pcm_sha256"]
        for previous, next_chunk in ((0, 3), (3, 5), (7, 9)):
            assert cases[previous]["tail_sha256"] == cases[next_chunk]["prefix_sha256"]
        print(json.dumps({"chunk_frames": CHUNK_FRAMES, "overlap_frames": OVERLAP_FRAMES, "cases": cases}, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
