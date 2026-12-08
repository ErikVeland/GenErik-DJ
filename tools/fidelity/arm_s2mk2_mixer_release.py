"""Render both scratch voices through TDJ1's native deck mixer."""

import argparse
from itertools import product
import json
from pathlib import Path
from struct import unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, get, pair, put, regs, sentinel, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_s2mk2_release_voice import DECK_HANDLERS, ReleaseTiming
from arm_s2mk2_resume_edges import FileEdgeRelease
from arm_scratch_release_cache import CONTROLLER, TAG, words
from compare_key_lock import ArchiveStretch, float_word


AUDIO_CALLBACK = 0x16E662
WRITE_CLOCK_INPUT = 0x16E804
DECK_MIX_COMPLETE = 0x16E93C
MIX_VOICE = 0x190174
VOICE_MIX_COMPLETE = 0x190178
CACHE_READ = 0x197DA6
FIXTURE_CLOCK_PROVIDER = 0x7FF100


class MixerRelease(FileEdgeRelease):
    def __init__(self, archive):
        super().__init__(archive)
        self.hooks = [arm.hook_add(UC_HOOK_CODE, self.mixer_bridge, begin=address, end=address)
                      for address in (WRITE_CLOCK_INPUT, DECK_MIX_COMPLETE, MIX_VOICE, VOICE_MIX_COMPLETE,
                                      CACHE_READ, FIXTURE_CLOCK_PROVIDER, 0x1719A4)]

    def close(self):
        for hook in self.hooks:
            arm.hook_del(hook)

    def prepare_mixer(self, timing, key_lock, length, platter_rate):
        self.file_frames = length
        self.outgoing, self.incoming = self.prepare(True, key_lock, timing)
        for obj in (self.media, self.sound):
            put(obj + 0x5C, *words(length))
        allocate = self.archive.allocate
        fixture = get(voice + 0x1C8)[0]
        self.mixer = allocate(0x9800)
        arm.mem_write(self.mixer, bytes(arm.mem_read(fixture, 0x6D00)))
        put(voice + 0x1C8, self.mixer)
        put(get(CONTROLLER + 4)[0] + 0x34, self.mixer)
        empty = allocate(0x500)
        put(self.mixer + 0x18, self.outgoing, self.incoming, *([empty] * 254))
        self.work = [allocate(4096 * 4) for _ in range(4)]
        put(self.mixer + 4, *self.work)
        self.hardware = allocate(0x400)
        provider, table = allocate(0x20), allocate(0x20)
        put(provider, table)
        put(table, FIXTURE_CLOCK_PROVIDER | 1)
        self.route = allocate(0x200)
        self.left, self.right = [allocate(4096 * 4) for _ in range(2)]
        put(self.route + 4, self.left, self.right)
        put(self.hardware + 0x34, self.mixer)
        put(self.hardware + 0xA8, *([self.route] * 4))
        put(self.hardware + 0x2BC, provider)
        self.platter_rate = platter_rate
        self.renderer = None
        self.first_incoming_read = None
        for chunk in range(31000 // CHUNK_FRAMES, 44000 // CHUNK_FRAMES + 1):
            self.cache_block(0, chunk, 1, TAG // 2)

    def mixer_bridge(self, cpu, address, _size, _data):
        if address == WRITE_CLOCK_INPUT:
            put(self.route + 0x94, float_word(self.platter_rate), 1, 0, 0x3FCE3175)
        elif address == MIX_VOICE:
            self.renderer, self.context = (cpu.reg_read(reg) for reg in regs[:2])
        elif address == CACHE_READ and self.renderer == self.incoming and self.first_incoming_read is None:
            frame = pair(cpu.reg_read(regs[1]), cpu.reg_read(regs[2]))
            if frame >= 0:
                self.first_incoming_read = frame
        elif address == VOICE_MIX_COMPLETE and self.renderer == self.outgoing:
            ctx = self.context
            frame = pair(*get(ctx + 0x28, 2))
            count = pair(*get(ctx + 0x20, 2))
            left = get(ctx + 0x18)[0]
            offset = frame - self.callback_start
            self.old[offset:offset + count] = unpack(f"<{count}i", arm.mem_read(left, count * 4))
            self.segments.append((offset, count))
            self.renderer = None
        elif address == DECK_MIX_COMPLETE:
            cpu.reg_write(UC_ARM_REG_PC, sentinel)
        elif address in (FIXTURE_CLOCK_PROVIDER, 0x1719A4):
            cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

    def render(self, start, frames):
        self.callback_start = start
        self.old = [0] * frames
        self.segments = []
        for address in (*self.work, self.left, self.right):
            arm.mem_write(address, bytes(4 * frames))
        put(self.hardware + 0x24, *words(start))
        self.archive.call(AUDIO_CALLBACK, self.hardware, 0, 0, 0, stack_args=(0, 4 * frames))
        data = arm.mem_read(self.left, frames * 4)
        right = arm.mem_read(self.right, frames * 4)
        if self.stereo_pcm:
            self.mixed_right = list(unpack(f"<{frames}i", right))
        else:
            assert data == right
        return self.old, list(unpack(f"<{frames}i", data)), self.segments

    def measure(self, timing, key_lock, block, delay, length, *, platter_rate=0.5):
        self.prepare_mixer(timing, key_lock, length, platter_rate)
        first = timing.command_frame + delay
        warm_callbacks = max(4, (512 + block - 1) // block)
        for frame in range(first - warm_callbacks * block, first, block):
            _, warm, segments = self.render(frame, block)
        assert min(warm) > 0
        assert segments == [(n, min(128, block - n)) for n in range(0, block, 128)]
        # Restore the position and timestamp of the supplied release report after warming the audio path.
        put(self.mixer + 0x1C20, *words(timing.source_frame))
        put(self.mixer + 0x3C20, *words(timing.command_frame - timing.report_age))
        self.dispatch(DECK_HANDLERS[0], 1)
        boundary = pair(*get(self.incoming + 0x190, 2))
        entry = pair(*get(self.incoming + 0xC, 2))
        assert boundary == pair(*get(self.outgoing + 0x198, 2))
        self.prepare_incoming(entry, timing, key_lock)
        old, mixed = [], []
        for frame in range(first, max(boundary, first) + 12 * block, block):
            outgoing, output, _ = self.render(frame, block)
            old.extend(outgoing)
            mixed.extend(output)
        origin = max(first, boundary)
        first_incoming = next(first + n for n, (a, b) in enumerate(zip(old, mixed)) if a != b)
        last_outgoing = max(first + n for n, value in enumerate(old) if value)
        phase = origin - first
        lead_in = 0
        if entry < 0:
            step = 1 if key_lock else timing.rate
            while entry + lead_in * step < 0:
                offset = (phase + lead_in) % block
                lead_in += min(block - offset, 128 - offset % 128)
        assert first_incoming == origin + lead_in + 1, (block, timing, entry, boundary, first_incoming, lead_in)
        assert last_outgoing >= origin + 254, (block, first, boundary, last_outgoing)
        return dict(block=block, synced=timing.synced, key_lock=key_lock, rate=timing.rate, length=length,
                    first_callback=first, boundary=boundary, entry=entry, first_incoming=first_incoming,
                    first_incoming_read=self.first_incoming_read,
                    last_outgoing=last_outgoing, outgoing_frames=last_outgoing - origin + 1, lead_in=lead_in,
                    ahead=phase, silent=sum(value == 0 for value in mixed[phase:phase + 256]))


def compare_head(cases, path):
    reference = {(case["block"], case["key_lock"], case["rate"], case["ahead"]): case
                 for case in cases if case["entry"] < 0}
    comparison = []
    for case in map(json.loads, path.read_text().splitlines()):
        original = reference[case["block"], bool(case["keylock"]), case["rate"], case["ahead"]]
        assert case["lead_in"] == original["lead_in"], (case, original)
        original_source = original["first_incoming_read"] * (case["rate"] if case["keylock"] else 1)
        case["archive_source_entry"] = original_source
        case["source_error"] = abs(case["entry"] - original_source)
        assert case["source_error"] <= 2, (case, original)
        comparison.append(case)
    assert len(comparison) == 6
    return comparison


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--host-capture", type=Path)
    args = parser.parse_args()
    archive = ArchiveStretch(b"")
    mixer = MixerRelease(archive)
    try:
        cases = []
        for synced, lock, rate, block, delay in product(
            (False, True), (False, True), (1, 1.25), (64, 96, 128, 160, 256, 512), (0, 63, 127)
        ):
            cases.append(mixer.measure(ReleaseTiming(synced=synced, rate=rate), lock, block, delay, 300000))
        for lock, rate, block in product((False, True), (1, 1.25), (64, 128, 256)):
            timing = ReleaseTiming(source_frame=299500, rate=rate)
            cases.append(mixer.measure(timing, lock, block, 0, 300000))
        for block, lock, rate, early in product((64, 96, 128, 160, 256, 512), (False, True), (0.8, 1, 1.25), (False, True)):
            timing = ReleaseTiming(source_frame=0, command_frame=98945 if early else 88400,
                                   beat_tick=18432 if early else 16384, rate=rate, synced=True)
            cases.append(mixer.measure(timing, lock, block, 0, 300000))
        compared = compare_head(cases, args.host_capture) if args.host_capture else []
        print(json.dumps(dict(cases=cases, host_comparisons=compared), indent=2))
    finally:
        mixer.close()
        archive.accelerate.close()


if __name__ == "__main__":
    main()
