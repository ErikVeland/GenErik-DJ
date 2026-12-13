"""Withhold the incoming TDJ1 cache until a selected callback."""

from itertools import product
import json
from math import ceil
from struct import pack, unpack_from

from arm_hotcue_launch import arm, beat, get, pair, put
from arm_key_lock_cache import CHUNK_FRAMES
from arm_rendered_synced_play_flux import RenderedFluxReferencePlay
from arm_rendered_live_sync import SOURCE_BPMS
from arm_scratch_release_cache import TAG
from compare_key_lock import ArchiveStretch, word_float


class ColdFluxReferencePlay(RenderedFluxReferencePlay):
    stereo_pcm = True

    def cache_block(self, index, chunk, speed, tag):
        super().cache_block(index, chunk, speed, tag)
        cache = self.caches[index]
        slot = get(cache + 0x30B94)[0] - 1
        left, right = get(cache + 0x25000 + slot * 0x30 + 8, 2)
        size = get(cache + 0x25000 + slot * 0x30 + 0x1C)[0]
        start = chunk * CHUNK_FRAMES
        arm.mem_write(left, pack(f"<{size}i", *range(start, start + size)))
        arm.mem_write(right, pack("<i", 65536) * size)

    def cold_start(self, selected, locked, flux, block, delay_blocks, parked=9 * beat + 3900):
        result = self.measure(selected, locked, flux, 2048, 10100, 38000, parked)
        engine, _, old, replacements = self.layout
        follower = selected ^ 1
        follower_voices = self.live_replacements([old[follower], *replacements], follower)
        reference_voices = self.live_replacements([old[selected], *replacements], selected)
        assert follower_voices and reference_voices and self.descriptors
        incoming, start, cursor = min(follower_voices, key=lambda voice: voice[1])
        deadline = min(unpack_from("<q", descriptor, 0x14)[0] for descriptor in self.descriptors)
        event = result["output_frame"]
        assert (result["play_entry"][1] == result["shared_tick"]) == (parked is None)
        activation = max(start, event)
        origin = activation - block
        if delay_blocks is None:
            late_frames = 1.25 * 60 * 44100 / SOURCE_BPMS[selected]
            delay_blocks = ceil((max(deadline, event) - origin + late_frames) / block)
        delivery = origin + delay_blocks * block
        reference = [voice for voice, _, _ in reference_voices]
        foreground = [voice for voice, _, _ in follower_voices]
        tail = max(0, delivery - start) * 2 + 4096
        late = range(cursor // CHUNK_FRAMES - 1, (cursor + tail) // CHUNK_FRAMES + 1)
        assert all(position // CHUNK_FRAMES not in late for _, _, position in reference_voices)
        rates = {word_float(speed) for _, _, speed, kind in self.requests if kind == 3}
        formats = [(0, 1), *((1, rate) for rate in sorted(rates - {1}))]
        for index, rate in formats:
            for chunk in range(late.stop):
                if chunk not in late:
                    self.cache_block(index, chunk, rate, TAG)
        self.prepare_render_context(engine, block)

        def render(deck, renderers, frame):
            put(self.context + 0x38, engine + 0x1C20 + deck * 8, engine + 0x3C20 + deck * 8)
            return self.render(renderers, frame, block)

        for frame in range(origin - 512, origin, block):
            render(selected, reference, frame)
        audio = []
        cursors = []
        reference_silent = 0
        for frame in range(origin, max(deadline, delivery) + 512, block):
            if frame == delivery:
                for index, rate in formats:
                    for chunk in late:
                        self.cache_block(index, chunk, rate, TAG)
            cursors.append((frame - start, pair(*get(incoming + 0xC, 2))))
            audio.extend(render(follower, foreground, frame) if frame >= event else [(0, 0)] * block)
            reference_silent += render(selected, reference, frame).count((0, 0))
        first = next((i for i, (_, sample) in enumerate(audio) if sample), None)
        assert first is not None, (result, cursor, start, delivery, cursors)
        first_frame = first + origin
        assert first_frame == max(activation, delivery) + 1
        assert reference_silent == 0
        delivery_cursor = cursors[delay_blocks][1]
        cache_speed = 1 if locked else SOURCE_BPMS[selected] / SOURCE_BPMS[follower]
        expected_cursor = cursor + max(0, delivery - activation) * cache_speed
        assert abs(delivery_cursor - expected_cursor) < 2
        settled = first + 255
        left, right = audio[settled]
        result.update(callback=block, scheduled_fade=start - event, deadline=deadline - event,
                      delivery=delivery - event, first_audible=first_frame - event, cache_entry=cursor,
                      cache_frame_at_delivery=delivery_cursor,
                      settled_cache_frame=65536 * left / right, reference_silent=reference_silent,
                      initial_cursors=cursors[:3], delivery_cursors=cursors[delay_blocks:delay_blocks + 3])
        return result


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = ColdFluxReferencePlay(archive)
        for inputs in product((0, 1), (False, True), (False, True), (64, 128), (0, 1, 2, 5, 9, None)):
            print(json.dumps(replay.cold_start(*inputs)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
