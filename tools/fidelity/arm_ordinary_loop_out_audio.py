"""Render the outgoing and incoming TDJ1 voices at an ordinary synced Loop Out."""

from itertools import product
import json

from arm_hotcue_launch import beat, get, pair
from arm_key_lock_cache import CHUNK_FRAMES
from arm_ordinary_loop_out import OrdinaryLoopOut
from arm_scratch_release_cache import TAG
from compare_key_lock import ArchiveStretch, word_float


class LoopExitMix(OrdinaryLoopOut):
    def toggle(self, player, tick, enabled):
        if not enabled:
            old, slots = self.layout[2:]
            self.outgoing = self.live_replacements(old + slots, self.selected)
        super().toggle(player, tick, enabled)

    def render_replacement(self, engine, slots, selected, deadline, source, block):
        fade_start = deadline - 255
        incoming, = [renderer for renderer, launch, cursor in self.live_replacements(slots, selected)
                     if launch == fade_start and abs(cursor - source) <= 256]
        assert self.retirements == [(selected + 1, deadline)]

        outgoing = []
        chunks = set(range((source - 512) // CHUNK_FRAMES, (source + 1024) // CHUNK_FRAMES + 1))
        for renderer, launch, cursor in self.outgoing:
            retirement = pair(*get(renderer + 0x198, 2))
            if launch >= deadline or retirement < fade_start - 512 or retirement <= launch:
                continue
            assert word_float(get(renderer + 0x1E0)[0]) == 1
            first_chunk = max(0, (cursor - 512) // CHUNK_FRAMES)
            last_chunk = (cursor + min(retirement, deadline) - launch + 1024) // CHUNK_FRAMES
            chunks.update(range(first_chunk, last_chunk + 1))
            outgoing.append((renderer, launch, retirement))
        assert outgoing
        for chunk in sorted(chunks):
            self.cache_block(0, chunk, 1, TAG)

        self.prepare_render_context(engine, block)
        origin = min(fade_start - 512, min(launch for _, launch, _ in outgoing))
        old_pcm, new_pcm = [], []
        for frame in range(origin, deadline + 2 * block, block):
            active = [renderer for renderer, launch, retirement in outgoing
                      if launch < frame + block and retirement + 256 > frame]
            old_pcm.extend(right for _, right in self.render(active, frame, block))
            new_pcm.extend(right for _, right in self.render((incoming,) if fade_start < frame + block else (),
                                                            frame, block))
        first = next(index for index, sample in enumerate(new_pcm) if sample) + origin
        last = max(index for index, sample in enumerate(old_pcm) if sample) + origin
        assert first == deadline - 254 and last - deadline in (-2, -1)

        cut = deadline - origin
        plateau = 1 << 20
        for age in range(255):
            before = old_pcm[cut - 255 + age] / plateau
            after = new_pcm[cut - 255 + age] / plateau
            assert abs(before - (last - deadline + 256 - age) / 256) < 0.00004
            assert abs(after - age / 256) < 0.00004
        assert all(old + new > 0 for old, new in zip(old_pcm[cut - 383:cut + 128], new_pcm[cut - 383:cut + 128]))
        self.envelope = {
            "last_outgoing_sample_from_deadline": last - deadline,
            "gain_at_offsets": [[offset, old_pcm[cut + offset] / plateau, new_pcm[cut + offset] / plateau]
                                for offset in (-300, -255, -254, -192, -128, -64, -2, -1, 0, 1)],
        }
        return first


def main():
    archive = ArchiveStretch(b"")
    try:
        probe = LoopExitMix(archive)
        probe.tablet = True
        for args in product((0, 1), (96, 150), (False, True), (beat // 2, beat, 2 * beat), (4096, 24576), (64, 128)):
            result = probe.replay(*args)
            print(json.dumps(dict(result, callback_frames=args[-1], **probe.envelope)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
