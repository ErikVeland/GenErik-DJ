"""Replay the TDJ1 S2 MK2 slow-release command through both audio voices."""

import json
from dataclasses import dataclass
from hashlib import sha256
from itertools import product
from struct import pack, unpack

from unicorn import UC_HOOK_CODE

from arm_hotcue_launch import arm, deck, entries, get, message, pair, put, regs, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_scratch_release_cache import BLOCK, CLOCK, CONTROLLER, REPLY, SOURCE, TAG, words
from arm_scratch_release_mix import ScratchMix
from compare_key_lock import ArchiveStretch, float_word, word_float


DECK_HANDLERS = (0x2A988, 0x2C268, 0x2EB58, 0x30D2C)
REPORTED_SOURCE = 50_000
MESSAGE_TIME = 88_400
VOICE_BOUNDARY = 88_456
NOMINAL_RATE = 1.25


@dataclass(frozen=True)
class ReleaseTiming:
    source_frame: int = REPORTED_SOURCE
    command_frame: int = MESSAGE_TIME
    report_age: int = 0
    beat_tick: int = 16_384
    rate: float = NOMINAL_RATE
    synced: bool = False
    flux: bool = False


class S2ReleaseVoice(ScratchMix):
    def __init__(self, archive):
        super().__init__(archive)
        self.mode = 0
        self.base = archive.cursor
        self.bridges.update({
            0x32DBF6: self.boolean_field,
            0x32D736: self.integer_field,
            0x3318E0: self.notification_time,
            0x3B26B0: archive.runtime_noop,
            0x3B2290: archive.runtime_noop,
        })
        for address in (0x32DBF6, 0x3318E0, 0x3B26B0, 0x3B2290):
            arm.hook_add(UC_HOOK_CODE, self.bridge, begin=address, end=address)

    def boolean_field(self, _, field, output, _unused):
        arm.mem_write(output, bytes((self.mode if field == 0x6D else 0,)))
        return 1

    @staticmethod
    def integer_field(_, field, output, _unused):
        put(output, 8 if field == 0x6E else 0)
        return 1

    @staticmethod
    def notification_time(*_):
        arm.reg_write(regs[1], 0)
        return 0

    def prepare(self, playing, key_lock, timing):
        if self.archive.cursor > self.base:
            arm.mem_write(self.base, bytes(self.archive.cursor - self.base))
            self.archive.cursor = self.base
        self.install(timing.rate, key_lock)
        allocate = self.archive.allocate
        outgoing, incoming = self.renderer, allocate(0x500)
        for renderer in (outgoing, incoming):
            self.archive.call(0x194030, renderer, 2)
            put(renderer + 0x134, 1 << 24)
            put(renderer + 0x160, 1 << 24)
        engine = get(voice + 0x1C8)[0]
        put(engine, CLOCK)
        put(engine + 0x1C, incoming)
        put(engine + 0x6C34, 17)
        arm.mem_write(voice + 0x100, b"\0")
        self.archive.call(0x17B980, voice, 8_000_000, 0, 0, stack_args=(float_word(120), 0, 0, 0, 0, 0))
        arm.mem_write(voice + 0x101, b"\1")
        arm.mem_write(deck + 0xC1, bytes((playing, 0, playing)))
        put(deck + 0x190, float_word(timing.rate))
        arm.mem_write(deck + 0x14, bytes((timing.synced, 0, timing.flux)))
        put(entries + 4, *words(timing.beat_tick))
        queue, mixer = allocate(64), allocate(0x90)
        put(CONTROLLER + 0x18, queue, queue + 64)
        put(CONTROLLER + 4, mixer)
        put(mixer + 0x24, *words(timing.command_frame))
        put(mixer + 0x34, engine)
        put(engine + 0x1C20, *words(timing.source_frame))
        put(engine + 0x3C20, *words(timing.command_frame - timing.report_age))
        put(CLOCK + 0x24, *words(timing.command_frame))
        return outgoing, incoming

    def dispatch(self, handler, mode):
        put(message, 0x26)
        self.mode = mode
        self.requests.clear()
        put(self.caches[0] + 0x30C30, 0, 0)
        self.archive.call(handler, CONTROLLER, message, entries, REPLY)

    def launch(self, handler, playing, key_lock, mode, timing):
        outgoing, incoming = self.prepare(playing, key_lock, timing)
        self.dispatch(handler, mode)
        return outgoing, incoming

    def run(self, handler, playing, key_lock, mode, override):
        outgoing, incoming = self.launch(handler, playing, key_lock, mode, ReleaseTiming())
        requests = [[source, frame, word_float(rate), kind] for source, frame, rate, kind in self.requests]
        case = {"handler": hex(handler), "playing": playing, "key_lock": key_lock, "mode": mode,
                "override_rate": override, "requests": requests}
        if not playing:
            assert requests == [] and get(incoming + 0x1C0)[0] == 0
            return case

        raw_start = pair(*get(incoming + 0xC, 2))
        assert get(incoming + 0x1C0)[0] == 18 and arm.mem_read(voice + 0x100, 2) == bytes(2)
        assert requests == [[SOURCE, 50_512, 1, 5], [SOURCE, 40_205 if key_lock else 50_308,
                                                     NOMINAL_RATE if key_lock else 1, 3]], requests
        assert raw_start == requests[1][1]
        assert pair(*get(incoming + 0x190, 2)) == pair(*get(outgoing + 0x198, 2)) == VOICE_BOUNDARY
        case["blocks"] = self.render_pair(outgoing, incoming, key_lock, override)
        return case

    def render_pair(self, outgoing, incoming, key_lock, override):
        allocate = self.archive.allocate
        context = allocate(0x200)
        left, right, *scratch = (allocate(4096 * 4) for _ in range(6))
        put(context, *scratch)
        put(context + 0x10, 0x1000, 0, left, right)
        put(context + 0x20, BLOCK, 0)
        put(context + 0x30, left, right, allocate(8), allocate(8))
        for chunk in range(35_000 // CHUNK_FRAMES - 1, 53_000 // CHUNK_FRAMES + 2):
            self.cache_block(0, chunk, 1, TAG // 2)
        if key_lock:
            for chunk in range(40_000 // CHUNK_FRAMES - 1, 42_000 // CHUNK_FRAMES + 2):
                self.cache_block(1, chunk, NOMINAL_RATE, TAG)

        blocks = []
        for index in range(-2, 5):
            override_active = index < 2
            put(context + 0x28, *words(VOICE_BOUNDARY + index * BLOCK))
            put(context + 0x44, float_word(override if override_active else 0), int(override_active), 0, 0x3FCE3175)
            for buffer in (left, right, *scratch):
                arm.mem_write(buffer, bytes(BLOCK * 4))
            self.archive.call(0x194C40, outgoing, context)
            old = unpack(f"<{BLOCK}i", arm.mem_read(left, BLOCK * 4))
            before = pair(*get(incoming + 0xC, 2))
            self.archive.call(0x194C40, incoming, context)
            mixed = unpack(f"<{BLOCK}i", arm.mem_read(left, BLOCK * 4))
            assert mixed == unpack(f"<{BLOCK}i", arm.mem_read(right, BLOCK * 4))
            advance = pair(*get(incoming + 0xC, 2)) - before
            changed = sum(a != b for a, b in zip(old, mixed))
            if index >= 0:
                assert advance == (BLOCK if key_lock else BLOCK * NOMINAL_RATE)
                assert changed == (BLOCK - 1 if index == 0 else BLOCK)
                assert min(mixed) > 0
            else:
                assert advance == changed == 0
            blocks.append({"index": index, "override": override_active, "incoming_advance": advance,
                           "outgoing_cursor": pair(*get(outgoing + 0xC, 2)), "mixed_min": min(mixed),
                           "mixed_max": max(mixed), "incoming_samples": changed,
                           "incoming_sha256": sha256(pack(f"<{BLOCK}i", *(b - a for a, b in zip(old, mixed)))).hexdigest()})
        assert blocks[3]["outgoing_cursor"] == blocks[-1]["outgoing_cursor"]
        assert blocks[2]["outgoing_cursor"] - blocks[1]["outgoing_cursor"] == BLOCK * override
        return blocks


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = S2ReleaseVoice(archive)
        cases = [replay.run(handler, playing, locked, mode, override)
                 for handler, playing, locked, mode, override
                 in product(DECK_HANDLERS, (False, True), (False, True), (0, 1), (-0.5, 0.5))]
        for handler, locked in product(DECK_HANDLERS, (False, True)):
            contributions = {
                tuple(block["incoming_sha256"] for block in case["blocks"])
                for case in cases if case["handler"] == hex(handler) and case["playing"] and case["key_lock"] == locked
            }
            assert len(contributions) == 1, (handler, locked, contributions)
        print(json.dumps({"cases": cases}, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
