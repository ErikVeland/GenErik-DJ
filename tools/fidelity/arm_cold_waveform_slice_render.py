"""Replay the archived mixer after moving a held slice following Play and Stop."""

import json
from pathlib import Path
from struct import pack, unpack
import subprocess
import sys

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC

from arm_hotcue_launch import arm, beat, deck, get, pair, put, regs, sentinel, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_scratch_release_cache import BLOCK, TAG, words
from arm_scratch_release_mix import ScratchMix
from compare_key_lock import ArchiveStretch, float_word


def capture(flux, entered, mode=1):
    from arm_waveform_slice_play_handoff import (
        StopAfterSlicePlay, create_restored_cue, initialize_modes, replay,
    )

    class SliceCommand(StopAfterSlicePlay):
        def dispatch_until(self, tick):
            # The native slice dispatcher copies the deck gain into the voice command.
            put(voice + 0xFC, float_word(1))
            return super().dispatch_until(tick)

        def intercept(self, cpu, address):
            if self.dispatching and self.phase in ('move', 'lift') and address == 0x18F24A:
                self.descriptors.append(bytes(cpu.mem_read(cpu.reg_read(regs[1]), 0x84)))
            return super().intercept(cpu, address)

        def touch_event(self, code):
            if mode != 1 and code == 0xC3 and self.phase == "move":
                put(deck + 0x168, mode, mode, mode)
            if mode != 1 and code == 0xC4:
                reentry = self.launches[-1]
                assert self.dispatch_until(reentry) == []
                assert len(self.dispatch_until(reentry + 1)) == 1
                self.tick = reentry + 1
            elif code == 0xC4 and self.descriptors:
                self.tick += beat // 8
                original = self.descriptors[0]
                expected = unpack("<q", original[0x24:0x2C])[0]
                assert self.dispatch_until(self.tick) == [(self.tick - 1, expected, 22050 // 8)]
            return super().touch_event(code)

    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    probe = SliceCommand(flux, entered, move_column=4, hold_reentry=mode == 1)
    probe.descriptors = []
    replay(9, False, True, flux, True, beat, 0, seek, length, 0xC4,
           restored_cue=record, clock_probe=probe, press=0xC2)
    return probe.descriptors


class SliceMixer(ScratchMix):
    tagged = False
    stereo_pcm = False
    use_deck_callback = False

    def __init__(self, archive):
        super().__init__(archive)
        self.heap_start = archive.cursor

    def bridge(self, cpu, address, size, data):
        native_setup = (0x191480, 0x191574, 0x193674)
        if address != 0x1947EC and not (self.tagged and address in native_setup):
            super().bridge(cpu, address, size, data)

    def cache_block(self, index, chunk, rate, tag):
        cache = self.caches[index]
        slot = get(cache + 0x30B94)[0]
        super().cache_block(index, chunk, rate, tag)
        if self.tagged:
            # Divide out the voice gain using the steady right channel.
            left, right = get(cache + 0x25000 + slot * 0x30 + 8, 2)
            first = chunk * CHUNK_FRAMES
            arm.mem_write(left, pack(f"<{CHUNK_FRAMES}i", *(1024 * frame for frame in range(first, first + CHUNK_FRAMES))))
            arm.mem_write(right, pack("<i", 1 << 23) * CHUNK_FRAMES)

    def render_case(self, descriptor, delay, block):
        arm.mem_write(self.heap_start, bytes(self.archive.cursor - self.heap_start))
        self.archive.cursor = self.heap_start
        self.install(1, 0)
        allocate = self.archive.allocate
        engine = get(voice + 0x1C8)[0]
        clock = get(voice + 0x1C4)[0]
        if self.use_deck_callback:
            mixer = allocate(0x9800)
            arm.mem_write(mixer, bytes(arm.mem_read(engine, 0x6D00)))
            engine = mixer
            empty = allocate(0x500)
            put(engine + 0x18, self.renderer, *([empty] * 255))
        put(engine, clock)
        put(engine + 0x418, self.media)
        source_bank = self.media
        if self.tagged:
            # Register the archived row descriptors and their render state.
            source_bank = allocate(0x200)
            self.archive.imports[0x5D01CC] = self.archive.runtime_noop
            self.archive.call(0x174FA0, allocate(0x3000), source_bank, 0)
        put(engine + 0xC18, source_bank)
        put(engine + 0x6C34, 17)
        put(self.media + 0x54, 0, 0, 300_000, 0)
        self.archive.call(0x194030, self.renderer, 2)
        for offset in (0x134, 0x160):
            put(self.renderer + offset, 1 << 24)
        command = allocate(len(descriptor))
        arm.mem_write(command, descriptor)
        self.archive.call(0x18F24A, engine, command)

        deadline, stop, source = (pair(*get(command + offset, 2)) for offset in (0x14, 0x1C, 0x24))
        start = pair(*get(self.renderer + 0x190, 2))
        first_cursor = pair(*get(self.renderer + 0xC, 2))
        assert deadline - start == source - first_cursor == 255
        assert self.requests == [(7, first_cursor, float_word(1), 3)]
        left, right, *work = [allocate(4096 * 4) for _ in range(6)]
        hooks = []
        if self.use_deck_callback:
            hardware, route, provider, table = (allocate(size) for size in (0x400, 0x200, 0x20, 0x20))
            put(engine + 4, *work)
            put(provider, table)
            put(table, 0x7FF101)
            put(route + 4, left, right)
            put(hardware + 0x34, engine)
            put(hardware + 0xA8, *([route] * 4))
            put(hardware + 0x2BC, provider)

            def deck_bridge(cpu, address, _size, _data):
                if address == 0x16E804:
                    put(route + 0x94, float_word(1), 1, float_word(1), float_word(1))
                elif address == 0x16E93C:
                    cpu.reg_write(UC_ARM_REG_PC, sentinel)
                else:
                    cpu.reg_write(UC_ARM_REG_PC, cpu.reg_read(UC_ARM_REG_LR))

            hooks = [arm.hook_add(UC_HOOK_CODE, deck_bridge, begin=address, end=address)
                     for address in (0x16E804, 0x16E93C, 0x1719A4, 0x7FF100)]
        else:
            context = allocate(0x200)
            put(context, *work)
            put(context + 0x10, 0x1000, 0, left, right)
            put(context + 0x20, block, 0)
            put(context + 0x30, left, right, engine + 0x1C20, engine + 0x3C20)
            put(context + 0x44, float_word(1), 1, float_word(1), float_word(1))
        onset = None
        cursors = {}
        tags = {}
        ready = start + delay * block
        try:
            for frame in range(start, max(stop + 512, ready + block), block):
                if frame == ready:
                    first_read = source - 4096 if self.tagged else first_cursor
                    last_read = source + 4096 if self.tagged else source + stop - deadline + 512
                    for chunk in range(first_read // CHUNK_FRAMES, last_read // CHUNK_FRAMES + 1):
                        self.cache_block(0, chunk, 1, TAG)
                put(clock + 0x24, *words(frame))
                for buffer in (left, right, *work):
                    arm.mem_write(buffer, bytes(block * 4))
                cursors[frame] = pair(*get(self.renderer + 0xC, 2))
                if self.use_deck_callback:
                    put(hardware + 0x24, *words(frame))
                    self.archive.call(0x16E662, hardware, 0, 0, 0, stack_args=(0, 4 * block))
                else:
                    put(context + 0x28, *words(frame))
                    self.archive.call(0x194C40, self.renderer, context)
                samples = unpack(f"<{block}i", arm.mem_read(left, block * 4))
                gain = unpack(f"<{block}i", arm.mem_read(right, block * 4))
                if self.tagged:
                    tags.update((frame + index, 8192 * left / right)
                                for index, (left, right) in enumerate(zip(samples, gain)) if right >= 1 << 19)
                else:
                    assert samples == gain
                if onset is None:
                    onset = next((frame + index for index, sample in enumerate(samples) if sample), None)
        finally:
            for hook in hooks:
                arm.hook_del(hook)
        if ready < stop - 255:
            if not self.tagged:
                assert abs(cursors[ready] - (first_cursor + delay * block)) <= 1
            assert onset is not None and ready <= onset <= ready + 2
        else:
            assert onset is None
        row = dict(block=block, deadline=deadline, stop=stop, source=source,
                   ready=ready, cursor_at_ready=cursors[ready], first_audible=onset)
        return (row, tags) if self.tagged else row


def check_fixed_rate(probe, descriptor, block, rate):
    ready, warm = probe.render_case(descriptor, 0, block)
    delayed, late = probe.render_case(descriptor, 512 // block, block)
    shared = sorted(set(warm) & set(late))
    assert len(shared) > 512
    error = max(abs(warm[frame] - late[frame]) for frame in shared)
    assert error < 0.05, error
    first, last = shared[-257], shared[-1]
    actual_rate = (late[last] - late[first]) / (last - first)
    assert abs(actual_rate - rate) < 0.003, (rate, actual_rate)
    return dict(ready=ready, delayed=delayed, max_tag_error=error, measured_rate=actual_rate,
                warm_source_at_deadline=warm[ready["deadline"]])



def main():
    if sys.argv[2:3] == ["--descriptor"]:
        flux, entered = (value == "1" for value in sys.argv[3:5])
        mode = int(sys.argv[5]) if len(sys.argv) > 5 else 1
        print(json.dumps([descriptor.hex() for descriptor in capture(flux, entered, mode)]))
        return
    command = [sys.executable, str(Path(__file__).resolve()), sys.argv[1], "--descriptor"]
    archive = ArchiveStretch(b"")
    try:
        probe = SliceMixer(archive)
        cases = []
        probe.use_deck_callback = "--deck-callback" in sys.argv[2:]
        if "--fixed-rate-rows" in sys.argv[2:]:
            probe.tagged = probe.stereo_pcm = True
            for mode, rate in ((7, -1), (13, 5468 / 4096), (14, 0.75)):
                for flux, entered in ((0, 0), (0, 1), (1, 0), (1, 1)):
                    raw = subprocess.check_output([*command, str(flux), str(entered), str(mode)], text=True)
                    descriptor, = map(bytes.fromhex, json.loads(raw))
                    for block in (64, 128, 256):
                        row = check_fixed_rate(probe, descriptor, block, rate)
                        cases.append(dict(mode=mode, flux=bool(flux), entered_before_stop=bool(entered), **row))
            print(json.dumps(cases, indent=2))
            return
        for flux, entered in ((0, 0), (0, 1), (1, 0), (1, 1)):
            descriptors = subprocess.check_output([*command, str(flux), str(entered)], text=True)
            first, repeat = map(bytes.fromhex, json.loads(descriptors))
            assert abs(unpack("<q", repeat[0x14:0x1C])[0] - unpack("<q", first[0x1C:0x24])[0]) <= 1
            assert repeat[0x24:0x2C] == first[0x24:0x2C]
            rows = [probe.render_case(first, delay, block)
                    for block, delays in ((64, (0, 8, 48)), (128, (0, 4, 24)), (256, (0, 2, 12)))
                    for delay in delays]
            cases.append(dict(flux=bool(flux), entered_before_stop=bool(entered),
                              first_voice=rows, repeat_voice=probe.render_case(repeat, 4, 128)))
        print(json.dumps(cases, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
