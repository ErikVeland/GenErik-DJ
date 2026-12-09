"""Render ordinary Play, an active Stutter and tablet Loop Off on one TDJ1 clock."""

from itertools import product
import json

from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_R8

from arm_hotcue_launch import arm, beat, deck, get, pair, put, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_loop_off_held_stutter import HeldStutterLoopOff
from arm_scratch_release_cache import CLOCK, TAG, words
from compare_key_lock import ArchiveStretch, RATE, float_word


class SteadyStutterLoopOff(HeldStutterLoopOff):
    def replay(self, bpm, flux, block, lift, *, started_in_loop):
        arm.mem_write(self.heap_start, bytes(self.archive.cursor - self.heap_start))
        self.archive.cursor = self.heap_start
        self.install(bpm / 120, False)
        call = self.archive.call
        allocate = self.archive.allocate
        engine = get(voice + 0x1C8)[0]
        # Registration can submit approximately two seconds of repeats at once.
        renderers = (self.renderer, *(allocate(0x500) for _ in range(255)))
        put(engine, CLOCK)
        put(engine + 0x18, *renderers)
        put(engine + 0x418, self.media)
        put(engine + 0xC18, self.media)
        put(engine + 0x6C34, 17)
        put(self.media + 0x54, 0, 0, 300000, 0)
        for renderer in renderers:
            call(0x194030, renderer, 2)
            for offset in (0x134, 0x160):
                put(renderer + offset, 1 << 24)
        for chunk in range(200000 // CHUNK_FRAMES + 1):
            self.cache_block(0, chunk, 1, TAG)
        self.prepare_render_context(engine, block)
        tick, display = allocate(8), allocate(0x80)
        touch_frame = RATE + 1024
        off_frame = touch_frame + 512
        lift_frame = off_frame + 128
        put(CLOCK, RATE, 0, 4 * beat, 0, float_word(bpm))
        put(CLOCK + 0x24, RATE, 0)
        put(voice + 0x30, 300000 // 22050)
        for offset in (0x4C, 0x100, 0x10C, 0x188):
            arm.mem_write(voice + offset, b"\0")
        arm.mem_write(voice + 0x118, b"\1")
        call(0x176E10, voice, CLOCK, CLOCK, 4 * beat, 0, stack_args=(0,))
        if started_in_loop:
            call(0x179638, voice, CLOCK, 4 * beat, 0,
                 stack_args=(*words(2 * beat), *words(3 * beat), *words(2 * beat)))
        else:
            call(0x1791E0, voice, CLOCK, 4 * beat, 0, stack_args=(2 * beat, 0, 0))
        arm.mem_write(deck + 0xBC, b"\1")
        arm.mem_write(deck + 0x14, bytes((1, 1, flux)))
        put(deck + 0x1C, 2 * beat, 0, 3 * beat, 0)

        output = []
        cursor_at_off = None
        slice_renderer = None
        ordinary_pcm = []
        for frame in range(RATE, off_frame + 8192, block):
            put(CLOCK + 0x24, *words(frame))
            call(0x1737C8, tick, CLOCK, *words(frame))
            if frame == touch_frame:
                assert all(right for _, right in ordinary_pcm[-2 * block:])
                # Register the last column of the half-rate repeat through the native helper.
                start, end = 2 * beat + 5 * beat // 8, 2 * beat + 6 * beat // 8
                call(0x1799B0, voice, CLOCK, *get(tick, 2),
                     stack_args=(*words(start), *words(end), 1, 2, 0, 0, 0, 0, 0))
                call(0x17B980, voice, *words(start * 5_000_000 // beat), 0,
                     stack_args=(float_word(bpm), 0, 0, 0, 0))
                renderer_id = get(voice + 0x104)[0]
                slice_renderer = next(renderer for renderer in renderers
                                      if get(renderer + 0x1C0)[0] == renderer_id)
            elif frame == off_frame or (lift and frame == lift_frame):
                self.commands = []
                if frame == off_frame:
                    cursor_at_off = pair(*get(slice_renderer + 0xC, 2))
                    assert get(voice + 0x100)[0] & 255
                    self.tablet_loop_off(get(tick, 2))
                else:
                    call(0x183AFA, deck, CLOCK, *get(tick, 2))
                assert self.commands == []
                self.commands = None
                assert get(deck + 0x14)[0] >> 8 & 255 == 0
                assert get(voice + 0x144)[0] & 255 == 0
            active = tuple(renderer for renderer in renderers if get(renderer + 4)[0] & 255)
            pcm = self.render(active, frame, block)
            if frame < touch_frame:
                ordinary_pcm.extend(pcm)
            if frame >= off_frame:
                assert active == (slice_renderer,)
                assert pair(*get(slice_renderer + 0xC, 2)) == cursor_at_off + frame - off_frame + block
                output.extend(pcm)
            put(CLOCK + 0x24, *words(frame + block))
            if frame >= touch_frame:
                call(0x17F468, deck, CLOCK, display)
            call(0x176CD0, voice, CLOCK, 0, 0)
        assert all(right for _, right in output)
        first_source, last_source = (65536 * left / right for left, right in (output[0], output[-1]))
        assert abs(first_source - cursor_at_off) < 2
        assert abs(last_source - first_source - len(output) + 1) < 2
        return (cursor_at_off, round(first_source, 3), round(last_source, 3)), output


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay = SteadyStutterLoopOff(archive)
        # Run the archive's startup initializer for the SuperSlicer coefficient table.
        arm.reg_write(UC_ARM_REG_R8, 6)
        arm.emu_start(0x17D2EB, 0x17D454, count=300)
        assert arm.reg_read(UC_ARM_REG_PC) == 0x17D454
        for bpm, flux, block, started_in_loop in product((120, 150), (0, 1), (64, 128), (False, True)):
            held = replay.replay(bpm, flux, block, False, started_in_loop=started_in_loop)
            released = replay.replay(bpm, flux, block, True, started_in_loop=started_in_loop)
            assert held == released
            cursor, first, last = held[0]
            print(json.dumps(dict(bpm=bpm, flux=flux, block=block, started_in_loop=started_in_loop, cursor_at_loop_off=cursor,
                                  first_source=first, last_source=last, frames=len(held[1]))), flush=True)
    finally:
        archive.accelerate.close()
