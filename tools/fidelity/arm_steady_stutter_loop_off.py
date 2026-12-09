"""Render ordinary Play, an active Stutter and tablet Loop Off on one TDJ1 clock."""

from itertools import product
import json
from struct import unpack
import sys

from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_R8

from arm_hotcue_launch import arm, beat, deck, get, pair, put, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_loop_off_held_stutter import HeldStutterLoopOff
from arm_scratch_release_cache import CLOCK, TAG, words
from compare_key_lock import ArchiveStretch, RATE, float_word


class SteadyStutterLoopOff(HeldStutterLoopOff):
    source_bpms = (120, 120)

    def replay(self, bpm, flux, block, lift, *, started_in_loop, paired=False, peer_only=False):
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
        put(engine + 0x418, self.media, self.media, self.media)
        put(engine + 0xC18, self.media, self.media, self.media)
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
        peer_voice = None
        if paired:
            peer_voice = allocate(0x220)
            arm.mem_write(peer_voice, bytes(arm.mem_read(voice, 0x220)))
            put(peer_voice + 4, 2, 1)
            self.voices = [voice, peer_voice]
            call(0x176E10, peer_voice, CLOCK, CLOCK, 4 * beat, 0, stack_args=(0,))
            call(0x1791E0, peer_voice, CLOCK, 4 * beat, 0, stack_args=(3 * beat, 0, 0))
        if not peer_only:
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
        peer_output = []
        tail_frames = 65536 if paired else 8192
        for frame in range(RATE, off_frame + tail_frames, block):
            put(CLOCK + 0x24, *words(frame))
            call(0x1737C8, tick, CLOCK, *words(frame))
            if frame == touch_frame and not peer_only:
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
            elif not peer_only and (frame == off_frame or (lift and frame == lift_frame)):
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
            primary = tuple(renderer for renderer in active if get(renderer + 0x1A8)[0] != 2)
            pcm = self.render(primary, frame, block)
            if paired:
                for renderer in active:
                    if get(renderer + 0x1A8)[0] == 2:
                        call(0x194C40, renderer, self.context)
                if frame >= off_frame:
                    channels = [unpack(f"<{block}i", arm.mem_read(buffer, 4 * block)) for buffer in self.buffers[:2]]
                    peer_output.extend((left - a_left, right - a_right)
                                       for left, right, (a_left, a_right) in zip(*channels, pcm))
            if frame < touch_frame:
                ordinary_pcm.extend(pcm)
            if frame >= off_frame and not peer_only:
                assert primary == (slice_renderer,)
                assert pair(*get(slice_renderer + 0xC, 2)) == cursor_at_off + frame - off_frame + block
                output.extend(pcm)
            put(CLOCK + 0x24, *words(frame + block))
            if not peer_only:
                if frame >= touch_frame:
                    call(0x17F468, deck, CLOCK, display)
                call(0x176CD0, voice, CLOCK, 0, 0)
            if paired:
                call(0x176CD0, peer_voice, CLOCK, 0, 0)
        if peer_only:
            return None, [], peer_output
        assert all(right for _, right in output)
        first_source, last_source = (65536 * left / right for left, right in (output[0], output[-1]))
        assert abs(first_source - cursor_at_off) < 2
        assert abs(last_source - first_source - len(output) + 1) < 2
        return (cursor_at_off, round(first_source, 3), round(last_source, 3)), output, peer_output


def peer_travel(pcm, bpm, block):
    assert all(right for _, right in pcm)
    first, last = (65536 * left / right for left, right in (pcm[0], pcm[-1]))
    for window in (pcm[:block], pcm[-block:]):
        begin, end = (65536 * left / right for left, right in (window[0], window[-1]))
        assert abs(end - begin - (block - 1) * bpm / 120) < 3
    return last - first


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        replay = SteadyStutterLoopOff(archive)
        # Run the archive's startup initializer for the SuperSlicer coefficient table.
        arm.reg_write(UC_ARM_REG_R8, 6)
        arm.emu_start(0x17D2EB, 0x17D454, count=300)
        assert arm.reg_read(UC_ARM_REG_PC) == 0x17D454
        paired = "--paired" in sys.argv[2:]
        cases = product((90, 120, 150), (0, 1), (128,), (True,)) if paired else product(
            (120, 150), (0, 1), (64, 128), (False, True))
        peer_controls = {}
        for bpm, flux, block, started_in_loop in cases:
            held = replay.replay(bpm, flux, block, False, started_in_loop=started_in_loop, paired=paired)
            released = replay.replay(bpm, flux, block, True, started_in_loop=started_in_loop, paired=paired)
            assert held == released
            cursor, first, last = held[0]
            result = dict(bpm=bpm, flux=flux, block=block, started_in_loop=started_in_loop, cursor_at_loop_off=cursor,
                          first_source=first, last_source=last, frames=len(held[1]))
            if paired:
                if bpm not in peer_controls:
                    peer_controls[bpm] = replay.replay(bpm, flux, block, False, started_in_loop=started_in_loop,
                                                       paired=True, peer_only=True)[2]
                assert held[2] == peer_controls[bpm]
                travel = peer_travel(held[2], bpm, block)
                result.update(peer_source_travel=round(travel, 3),
                              phase_change_beats=round((last - first - travel) / 22050, 6))
            print(json.dumps(result), flush=True)
    finally:
        archive.accelerate.close()
