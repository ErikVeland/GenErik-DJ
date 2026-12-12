"""Replay prepared saved-loop preview and promoted lift through the TDJ1 cache router."""

from itertools import product
import json
from math import ceil
from struct import unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, get, message, pair, put, regs, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_playing_hotcue_keylock import CUE, CUE_LIST, HotcueMix, TIMING
from arm_scratch_release_cache import CLOCK, CONTROLLER, SOURCE, TAG, words
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float


ORIGIN = 430080
LOOP_IN, LOOP_OUT = RATE, RATE * 3 // 2
TICKS_PER_BEAT = 5_000_000
PREVIEW, PLAY, LIFT, MIX, INSTALL = 0x180D28, 0x36EBC, 0x373EC, 0x194C40, 0x18F24A


def signed_remainder(a, b, c, d):
    value, divisor = pair(a, b), pair(c, d)
    remainder = abs(value) % abs(divisor)
    return words(-remainder if value < 0 else remainder)


def empty_regions(_owner, _slot, regions, offset):
    put(regions, regions + 8, 0)
    put(offset, 0, 0)


class SavedLoopKeyLock(HotcueMix):
    def __init__(self, archive):
        super().__init__(archive)
        self.heap_start = archive.cursor
        self.installs = []
        self.resume_beats = []
        archive.imports.update({0x5D05CC: signed_remainder, 0x5D01CC: archive.runtime_noop})
        # Supply an empty slicing region list and skip UI notifications after lift.
        self.bridges[0x20C160] = empty_regions
        ui = (0x3B2AD0, 0x3B2974, 0x3B2558, 0xA5B3C, 0x331A7C, 0x42EE18)
        for address in ui:
            self.bridges[address] = archive.runtime_noop
        for address in (0x20C160, *ui):
            arm.hook_add(UC_HOOK_CODE, self.bridge, begin=address, end=address)
        arm.hook_add(UC_HOOK_CODE, self.record_install, begin=INSTALL, end=INSTALL)
        arm.hook_add(UC_HOOK_CODE, self.record_resume, begin=0x1790E8, end=0x1790E8)

    def record_install(self, cpu, _address, _size, _unused):
        descriptor = cpu.reg_read(regs[1])
        self.installs.append(tuple(pair(*get(descriptor + offset, 2)) for offset in (20, 36, 44, 52)))

    def record_resume(self, cpu, _address, _size, _unused):
        self.resume_beats.append(pair(*get(cpu.reg_read(UC_ARM_REG_SP), 2)))

    def prepare(self, speed, locked, sync, flux, block, launch, *, span=beat):
        arm.mem_write(self.heap_start, bytes(self.archive.cursor - self.heap_start))
        self.archive.cursor = self.heap_start
        self.installs.clear()
        self.resume_beats.clear()
        self.install(speed, locked)
        allocate = self.archive.allocate
        self.voices = (self.renderer, allocate(0x500))
        engine = get(voice + 0x1C8)[0]
        put(engine, CLOCK)
        put(engine + 0x18, *self.voices)
        put(engine + 0x6C34, 17)
        for renderer in self.voices:
            self.archive.call(0x194030, renderer, 2)
            put(renderer + 0x134, 1 << 24)
            put(renderer + 0x160, 1 << 24)
        arm.mem_write(voice + 0x100, b"\0")
        arm.mem_write(voice + 0x4C, b"\0")
        arm.mem_write(deck + 0xC1, b"\0\0")
        arm.mem_write(deck + 0x14, bytes((sync, 1, flux)))
        put(deck + 0x1C, 2 * beat, 0, 2 * beat + span, 0)
        put(deck + 0x3C, 4 * beat, 0, 4 * TICKS_PER_BEAT, 0)
        put(CONTROLLER, deck, 0, 2)
        put(CONTROLLER + 0xD8, 0)
        put(CUE_LIST, CUE)
        put(deck + 0x54, CUE_LIST, CUE_LIST + 4)
        put(CUE + 0x14, 4 * TICKS_PER_BEAT, 0, 1, 0, 1, span, 0, round(TICKS_PER_BEAT * span / beat), 0)
        self.clock_bpm = word_float(float_word(120 * speed if sync else 120))
        put(CLOCK, *words(launch), 20 * beat, 0, float_word(self.clock_bpm))
        put(CLOCK + 0x24, *words(ORIGIN))
        self.position_report, self.clock_report = engine + 0x1C20, engine + 0x3C20

        self.context = allocate(0x200)
        self.buffers = tuple(allocate(4096 * 4) for _ in range(6))
        left, right, *work = self.buffers
        put(self.context, *work)
        put(self.context + 0x10, 0x1000, 0, left, right)
        put(self.context + 0x20, block, 0)
        put(self.context + 0x30, left, right, self.position_report, self.clock_report)
        put(self.context + 0x44, float_word(1), 1, float_word(1), float_word(1))
        for index, rate, tag in ((0, 1, TAG), (1, speed, TAG * 2)):
            for chunk in range(int(39000 / rate) // CHUNK_FRAMES, ceil(95000 / rate / CHUNK_FRAMES)):
                self.cache_block(index, chunk, rate, tag)

    def mixer_pcm(self, frame, block, replace):
        put(self.context + 0x28, *words(frame))
        for channel in self.buffers:
            arm.mem_write(channel, bytes(block * 4))
        self.archive.call(MIX, self.voices[0], self.context)
        if replace:
            self.archive.call(MIX, self.voices[1], self.context)
        return tuple(unpack(f"<{block}i", arm.mem_read(channel, block * 4)) for channel in self.buffers[:2])

    def render(self, frame, block, replace):
        left, right = self.mixer_pcm(frame, block, replace)
        assert left == right
        return left

    def measure(self, speed, locked, flux, delay, block, callbacks):
        launch = ORIGIN + delay
        self.prepare(speed, locked, bool(delay), flux, block, launch)
        self.archive.call(PREVIEW, deck, CLOCK, 20 * beat, 0, stack_args=(0, 0, 0, 0, 0))
        preview_requests = self.source_requests()
        cache_rate = word_float(float_word(speed)) if locked else 1
        (scheduled, entry, cache_in, cache_out), = self.installs
        assert scheduled == launch and entry == cache_in
        assert abs(cache_in - LOOP_IN / cache_rate) <= 0.5
        assert abs(cache_out - LOOP_OUT / cache_rate) <= 0.5
        cache_lead = int(word_float(float_word(255 / word_float(float_word(speed)))))
        assert preview_requests == [
            [SOURCE, cache_in - cache_lead, cache_rate, 3],
            [SOURCE, cache_in, cache_rate, 3],
        ]
        lift = ORIGIN + callbacks * block
        for frame in range(ORIGIN, lift, block):
            preview = self.render(frame, block, False)
        report = pair(*get(self.position_report, 2))
        stamp = pair(*get(self.clock_report, 2))
        cursor = pair(*get(self.voices[0] + 0xC, 2))
        assert stamp == lift
        preview_tag = TAG * 2 if locked else TAG
        if lift >= launch + block:
            assert all(abs(sample - preview_tag) <= preview_tag / 100 for sample in preview)
        else:
            assert max(preview) > 0
        if locked:
            rendered = cursor - (cache_in - cache_lead)
            fade_remaining = max(0, 255 - rendered)
            assert abs(report - fade_remaining - cursor * cache_rate) <= 0.5


        put(CLOCK + 0x24, *words(lift))
        phase = 20 * beat + round((lift - launch) * beat * self.clock_bpm / (60 * RATE))
        put(TIMING, CLOCK, phase, 0)
        put(message, 0xA6)
        self.archive.call(PLAY, CONTROLLER, CLOCK, TIMING + 4)
        self.archive.call(LIFT, CONTROLLER, message, TIMING)
        assert get(CONTROLLER + 0xD8) == (0xFFFFFFFF,)
        assert arm.mem_read(deck + 0x15, 1) == bytes((not flux,))
        request = self.source_requests()[2:]
        deadline = source = None
        if flux:
            deadline, entry, _, _ = self.installs[-1]
            assert len(self.resume_beats) == 1
            source = round(self.resume_beats[0] * RATE / (2 * beat))
            assert len(request) == 1 and request[0][0] == SOURCE and request[0][2:] == [cache_rate, 3]
            assert request[0][1] == entry - cache_lead
            assert pair(*get(self.voices[1] + 0xC, 2)) == request[0][1]
        else:
            assert not request and not self.resume_beats and len(self.installs) == 1
        for frame in range(lift, max(lift, deadline or lift) + 1024, block):
            settled = self.render(frame, block, flux)
        assert all(abs(sample - preview_tag) <= preview_tag / 100 for sample in settled), settled[:4]
        return dict(rate=speed, key_lock=locked, flux=flux, wait=delay, block=block, lift=lift - ORIGIN,
                    preview_requests=preview_requests, preview_tag=preview[0], report_frame=report,
                    report_stamp=stamp - ORIGIN, report_cache_cursor=cursor, release_requests=request,
                    release_source=source, release_deadline=deadline - ORIGIN if flux else None,
                    settled_tag=settled[0])


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = SavedLoopKeyLock(archive)
        rows = [replay.measure(speed, locked, flux, delay, block, ceil(frames / block))
                for speed, locked, flux, delay, block, frames in
                product((0.8, 1.25, 1.5), (False, True), (False, True), (0, 512), (64, 96, 128), (1024, 2688))]
        rows.extend(replay.measure(speed, True, True, 512, block, ceil(frame / block))
                    for speed, block, frame in product((0.8, 1.25, 1.5), (64, 96, 128), (320, 384, 448)))
        print(json.dumps(rows, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
