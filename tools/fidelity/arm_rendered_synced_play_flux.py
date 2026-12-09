"""Render an ordinary TDJ1 Synced Play start against a running loop."""

from itertools import product
import json
from struct import unpack_from

from unicorn.arm_const import UC_ARM_REG_SP

from arm_hotcue_launch import arm, get, pair, put
from arm_key_lock_cache import CHUNK_FRAMES
from arm_scratch_release_cache import TAG
from arm_synced_play_flux import FluxReferencePlay
from compare_key_lock import ArchiveStretch, word_float


class RenderedFluxReferencePlay(FluxReferencePlay):
    def capture_play(self, cpu, _address, _size, _context):
        stack = cpu.reg_read(UC_ARM_REG_SP)
        self.play_entry = [pair(*get(stack + offset, 2)) for offset in (0x3C, 0x44)]

    def press_play(self, follower_index):
        _, _, old, replacements = self.layout
        renderers = [*old, *replacements]
        reference = self.live_replacements(renderers, follower_index ^ 1)
        for voice, _, _ in self.live_replacements(renderers, follower_index):
            arm.mem_write(voice + 4, b"\0")
        arm.mem_write(self.voices[follower_index] + 0x4C, b"\0")
        self.descriptors.clear()
        self.recording = True
        try:
            super().press_play(follower_index)
        finally:
            self.recording = False
        assert self.live_replacements(renderers, follower_index ^ 1) == reference

    def render_start(self, selected, locked, flux, offset, block, immediate):
        result = self.measure(selected, locked, flux, offset, 10100, 38000, None if immediate else 13700)
        engine, _, old, replacements = self.layout
        follower = selected ^ 1
        follower_voices = self.live_replacements([old[follower], *replacements], follower)
        reference_voices = self.live_replacements([old[selected], *replacements], selected)
        assert self.descriptors and follower_voices and reference_voices
        rates = {word_float(speed) for _, _, speed, kind in self.requests if kind == 3}
        high = max(cursor for _, _, cursor in follower_voices + reference_voices) + 8192
        for cache_index, rate in [(0, 1), *((1, rate) for rate in sorted(rates - {1}))]:
            for chunk in range(high // CHUNK_FRAMES + 1):
                self.cache_block(cache_index, chunk, rate, TAG)
        self.prepare_render_context(engine, block)
        event = result["output_frame"]
        first_renderer = min(start for _, start, _ in follower_voices)
        deadline = min(unpack_from("<q", descriptor, 0x14)[0] for descriptor in self.descriptors)
        reference_renderers = [voice for voice, _, _ in reference_voices]
        for frame in range(event - 512, event, block):
            put(self.context + 0x38, engine + 0x1C20 + selected * 8, engine + 0x3C20 + selected * 8)
            self.render(reference_renderers, frame, block)
        incoming, reference = [], []
        for frame in range(event, max(event, deadline) + 512, block):
            for deck, voices, output in ((selected, reference_voices, reference),
                                         (follower, follower_voices, incoming)):
                put(self.context + 0x38, engine + 0x1C20 + deck * 8, engine + 0x3C20 + deck * 8)
                output.extend(self.render([voice for voice, _, _ in voices], frame, block))
        first = next((index for index, (_, sample) in enumerate(incoming) if sample), None)
        assert first is not None, (result, follower_voices, [(frame, word_float(rate), kind)
                                                           for _, frame, rate, kind in self.requests[-8:]])
        onset = 1 if immediate else deadline - event - 254
        assert first == onset == max(0, first_renderer - event) + 1
        assert all(sample for _, sample in reference)
        gain = [incoming[first + offset][1] / incoming[-1][1] for offset in (0, 63, 127, 254)]
        assert all(abs(actual - expected) < 0.005
                   for actual, expected in zip(gain, (1 / 256, 0.25, 0.5, 255 / 256), strict=True))
        result.update(callback=block, immediate=immediate, deadline=deadline - event,
                      renderer_start=first_renderer - event, incoming_gain=gain,
                      first_audible=first, reference_silent=reference.count((0, 0)),
                      follower_voices=[(start - event, cursor) for _, start, cursor in follower_voices])
        return result


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = RenderedFluxReferencePlay(archive)
        for inputs in product((0, 1), (False, True), (False, True), (2048, 8192), (64, 128), (False, True)):
            print(json.dumps(replay.render_start(*inputs)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
