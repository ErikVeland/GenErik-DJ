"""Render the outgoing and incoming TDJ1 voices at an ordinary synced Loop Out."""

from itertools import product
import json
import sys

from arm_hotcue_launch import beat, get, pair, put, root
from arm_key_lock_cache import CHUNK_FRAMES
from arm_live_sync_button import MIX_CLOCK
from arm_live_sync_tempo import PENDING_TEMPO
from arm_ordinary_loop_out import OrdinaryLoopOut
from arm_scratch_release_cache import TAG, words
from compare_key_lock import ArchiveStretch, float_word, word_float


class LoopExitMix(OrdinaryLoopOut):
    def replay(self, selected, tempo, locked, loop_length, offset, block=128, *, change_tempo=False):
        self.locked = locked
        self.changed_tempo = tempo if change_tempo else None
        result = super().replay(selected, tempo, locked, loop_length, offset, block)
        if change_tempo:
            result.update(master_bpm=tempo, cache_rate=self.incoming_cache_rate)
        return result

    def consume(self, engine, selected, press):
        super().consume(engine, selected, press)
        if self.changed_tempo is None:
            return
        stamp = press + 2048
        put(root + 0x34, *words(stamp))
        put(MIX_CLOCK + 0x24, *words(stamp))
        self.archive.call(0x416E8, root, float_word(self.changed_tempo))
        self.archive.call(0x4C084, root)
        assert word_float(get(MIX_CLOCK + 0x10)[0]) == self.changed_tempo
        assert get(PENDING_TEMPO, 6) == (0,) * 6

    def toggle(self, player, tick, enabled):
        if not enabled:
            old, slots = self.layout[2:]
            self.outgoing = self.live_replacements(old + slots, self.selected)
        super().toggle(player, tick, enabled)

    def render_replacement(self, engine, slots, selected, deadline, source, block):
        fade_start = deadline - 255
        incoming, = [renderer for renderer, launch, cursor in self.live_replacements(slots, selected)
                     if launch == fade_start and abs(cursor - source) <= 512]
        assert self.retirements == [(selected + 1, deadline)]

        outgoing = []
        speed = word_float(get(incoming + 0x1E0)[0])
        self.incoming_cache_rate = speed if self.locked else 1
        assert any(word_float(rate) == self.incoming_cache_rate and kind == 3 and 0 <= source - frame <= 512
                   for _, frame, rate, kind in self.requests)
        chunks = {(self.incoming_cache_rate, chunk)
                  for chunk in range((source - 512) // CHUNK_FRAMES, (source + 1024) // CHUNK_FRAMES + 1)}
        for renderer, launch, cursor in self.outgoing:
            retirement = pair(*get(renderer + 0x198, 2))
            if launch >= deadline or retirement < fade_start - 512 or retirement <= launch:
                continue
            speed = word_float(get(renderer + 0x1E0)[0])
            cache_rate = speed if self.locked else 1
            first_chunk = max(0, (cursor - 512) // CHUNK_FRAMES)
            travel = int((min(retirement, deadline) - launch) * max(1, speed))
            last_chunk = (cursor + travel + 1024) // CHUNK_FRAMES
            chunks.update((cache_rate, chunk) for chunk in range(first_chunk, last_chunk + 1))
            outgoing.append((renderer, launch, retirement))
        assert outgoing
        for cache_rate, chunk in sorted(chunks):
            self.cache_block(int(cache_rate != 1), chunk, cache_rate, TAG)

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
        tolerance = 1 / 256 + 0.00004 if self.changed_tempo is not None else 0.00004
        for age in range(255):
            before = old_pcm[cut - 255 + age] / plateau
            after = new_pcm[cut - 255 + age] / plateau
            assert abs(before - (last - deadline + 256 - age) / 256) < tolerance
            assert abs(after - age / 256) < tolerance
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
        change_tempo = "--tempo-change" in sys.argv[2:]
        offsets = (8192, 24576) if change_tempo else (4096, 24576)
        for args in product((0, 1), (96, 150), (True,) if change_tempo else (False, True), (beat // 2, beat, 2 * beat), offsets, (64, 128)):
            result = probe.replay(*args, change_tempo=change_tempo)
            print(json.dumps(dict(result, callback_frames=args[-1], **probe.envelope)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
