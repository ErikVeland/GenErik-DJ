"""Replay the archived mixer after moving a held slice following Play and Stop."""

import json
from pathlib import Path
from struct import unpack
import subprocess
import sys

from arm_hotcue_launch import arm, beat, get, pair, put, regs, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_scratch_release_cache import BLOCK, TAG, words
from arm_scratch_release_mix import ScratchMix
from compare_key_lock import ArchiveStretch, float_word


def capture(flux, entered):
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
            if code == 0xC4 and self.descriptors:
                self.tick += beat // 8
                original = self.descriptors[0]
                expected = unpack("<q", original[0x24:0x2C])[0]
                assert self.dispatch_until(self.tick) == [(self.tick - 1, expected, 22050 // 8)]
            return super().touch_event(code)

    initialize_modes()
    record, seek, length = create_restored_cue(0, 6 * beat, 7 * beat)
    probe = SliceCommand(flux, entered, move_column=4, hold_reentry=True)
    probe.descriptors = []
    replay(9, False, True, flux, True, beat, 0, seek, length, 0xC4,
           restored_cue=record, clock_probe=probe, press=0xC2)
    return probe.descriptors


class SliceMixer(ScratchMix):
    def bridge(self, cpu, address, size, data):
        if address != 0x1947EC:
            super().bridge(cpu, address, size, data)

    def render_case(self, descriptor, delay, block):
        self.install(1, 0)
        allocate = self.archive.allocate
        engine = get(voice + 0x1C8)[0]
        clock = get(voice + 0x1C4)[0]
        put(engine, clock)
        put(engine + 0x418, self.media)
        put(engine + 0xC18, self.media)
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
        context = allocate(0x200)
        left, right, *work = [allocate(4096 * 4) for _ in range(6)]
        put(context, *work)
        put(context + 0x10, 0x1000, 0, left, right)
        put(context + 0x20, block, 0)
        put(context + 0x30, left, right, engine + 0x1C20, engine + 0x3C20)
        put(context + 0x44, float_word(1), 1, float_word(1), float_word(1))
        onset = None
        cursors = {}
        ready = start + delay * block
        for frame in range(start, max(stop + 512, ready + block), block):
            if frame == ready:
                for chunk in range(first_cursor // CHUNK_FRAMES, (source + stop - deadline + 512) // CHUNK_FRAMES + 1):
                    self.cache_block(0, chunk, 1, TAG)
            put(context + 0x28, *words(frame))
            put(clock + 0x24, *words(frame))
            for buffer in (left, right, *work):
                arm.mem_write(buffer, bytes(block * 4))
            cursors[frame] = pair(*get(self.renderer + 0xC, 2))
            self.archive.call(0x194C40, self.renderer, context)
            samples = unpack(f"<{block}i", arm.mem_read(left, block * 4))
            assert samples == unpack(f"<{block}i", arm.mem_read(right, block * 4))
            if onset is None:
                onset = next((frame + index for index, sample in enumerate(samples) if sample), None)
        if ready < stop - 255:
            assert abs(cursors[ready] - (first_cursor + delay * block)) <= 1
            assert onset is not None and ready <= onset <= ready + 2
        else:
            assert onset is None
        return dict(block=block, deadline=deadline, stop=stop, source=source,
                    ready=ready, cursor_at_ready=cursors[ready], first_audible=onset)


def main():
    if sys.argv[2:3] == ["--descriptor"]:
        flux, entered = (value == "1" for value in sys.argv[3:])
        print(json.dumps([descriptor.hex() for descriptor in capture(flux, entered)]))
        return
    command = [sys.executable, str(Path(__file__).resolve()), sys.argv[1], "--descriptor"]
    archive = ArchiveStretch(b"")
    try:
        probe = SliceMixer(archive)
        cases = []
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
