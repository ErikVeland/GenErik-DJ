"""Replay native loop release and a stripe jump with a Flux clock."""

import json
from itertools import product
from struct import unpack

from unicorn import UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_PC, UC_ARM_REG_SP

from arm_hotcue_launch import arm, beat, deck, get, pair, put, voice
from arm_s2mk2_release_voice import ReleaseTiming
from arm_s2mk2_resume_end import EndReport
from arm_scratch_release_cache import CLOCK, words
from compare_key_lock import ArchiveStretch, float_word


class StripeFluxFileEnd(EndReport):
    def __init__(self, archive):
        super().__init__(archive)
        self.release_requests = []
        self.bridges[0x33164A] = lambda *_: 1
        for address in (0xA5B3C, 0x331A7C, 0x42EE18, 0x1810F0, 0x17E8C4, 0x20C148):
            self.bridges[address] = archive.runtime_noop
            arm.hook_add(UC_HOOK_CODE, self.bridge, begin=address, end=address)
        for address in (0x182ADC, 0x1790E8):
            arm.hook_add(UC_HOOK_CODE, self.trace_release, begin=address, end=address)

    def trace_release(self, cpu, address, _size, _unused):
        if address == 0x182ADC:
            # The native loop flag write has run. Skip the notification allocation.
            cpu.reg_write(UC_ARM_REG_PC, 0x182B8D)
        else:
            self.release_requests.append(pair(*get(cpu.reg_read(UC_ARM_REG_SP), 2)))

    def replay(self, block, past_end, waits_for_bar, outgoing_capture=0, reference_tempo=120):
        archive = self.archive
        self.release_requests.clear()
        self.file_frames = 300_000
        phase = 5 * beat if waits_for_bar else 4 * beat + beat // 2
        timing = ReleaseTiming(source_frame=35_280, rate=1, command_frame=88_200,
                               beat_tick=phase, synced=True, flux=True)
        loop, released = self.prepare(True, False, timing)
        future = archive.allocate(0x500)
        archive.call(0x194030, future, 2)
        put(future + 0x134, 1 << 24)
        put(future + 0x160, 1 << 24)
        put(self.engine + 0x20, future)
        put(CLOCK, *words(timing.command_frame), *words(timing.beat_tick), float_word(reference_tempo))
        projected = (14 if past_end else 8) * beat + beat // 2
        put(deck + 0xF4, *words(timing.command_frame), *words(projected), float_word(120),
            0, 0, *words(timing.beat_tick))
        arm.mem_write(deck + 0xF1, b"\1")
        arm.mem_write(deck + 0x15, b"\1")
        arm.mem_write(voice + 0x100, b"\0\0")
        put(deck + 0x1C, *words(beat), *words(2 * beat))
        archive.call(0x183100, deck, CLOCK, *words(timing.beat_tick), stack_args=(0,))
        assert arm.mem_read(deck + 0x15, 1) == b"\0"
        release_beat, = self.release_requests
        assert abs(release_beat - projected) < beat
        release_frame = pair(*get(released + 0x190, 2))
        released_entry = pair(*get(released + 0xC, 2))
        assert (released_entry > self.file_frames) == past_end

        put(deck + 0x3C, *words(8 * beat), *words(40_000_000))
        reference = 8 * beat if waits_for_bar else phase
        archive.call(0x181338, deck, CLOCK, *words(reference), stack_args=(0, 0, 0))
        voices = [get(renderer + 0x1C0)[0] for renderer in (loop, released, future)]
        assert voices == [17, 18, 19], voices
        deadline = pair(*get(future + 0x190, 2))
        assert (release_frame < deadline) == waits_for_bar
        for renderer in (loop, released, future):
            self.prepare_incoming(pair(*get(renderer + 0xC, 2)), timing, False)

        context = archive.allocate(0x200)
        left, right, scratch_left, scratch_right = (archive.allocate(4096 * 4) for _ in range(4))
        buffers = (left, right, scratch_left, scratch_right)
        put(context, scratch_left, scratch_right, scratch_left, scratch_right)
        put(context + 0x10, 0x1000, 0, left, right)
        put(context + 0x20, block, 0)
        put(context + 0x30, left, right, self.engine + 0x1C20, self.engine + 0x3C20)
        put(context + 0x44, float_word(1), 1, float_word(1), float_word(1))

        def render(stamp, renderers):
            put(context + 0x28, *words(stamp))
            for buffer in buffers:
                arm.mem_write(buffer, bytes(block * 4))
            for renderer in renderers:
                archive.call(0x194C40, renderer, context)
            return unpack(f"<{block}i", arm.mem_read(left, block * 4))

        if outgoing_capture:
            assert past_end and waits_for_bar
            start = timing.command_frame - 1024
            output = []
            for callback in range(start, timing.command_frame + outgoing_capture, block):
                output.extend(render(callback, (loop,)))
            plateau = output[1023]
            assert plateau > 0
            return dict(release_frame=release_frame - timing.command_frame,
                        outgoing=[sample / plateau for sample in output[1024:1024 + outgoing_capture]])

        for callback in range(timing.command_frame, release_frame + 512, block):
            render(callback, (loop, released, future))
        source_report = pair(*get(self.engine + 0x1C20, 2))
        stamp = pair(*get(self.engine + 0x3C20, 2))
        report = self.poll(stamp, source_report, archive.call)
        ended = past_end and waits_for_bar
        assert report["file_end"] == ended and report["deck_playing"] != ended, report
        jumped = any(render(max(callback + block, deadline), (future,)))
        assert jumped != ended
        return dict(block=block, past_end=past_end, waits_for_bar=waits_for_bar,
                    projected_beat=projected, released_entry=released_entry,
                    release_frame=release_frame, deadline=deadline, report=report, jump_rendered=jumped)


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        probe = StripeFluxFileEnd(archive)
        cases = product((64, 128, 256), (False, True), (False, True))
        print(json.dumps([probe.replay(*case) for case in cases], indent=2))
    finally:
        archive.accelerate.close()
