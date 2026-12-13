"""Replay live Sync while the original replacement cache read arrives late."""

from itertools import groupby, product
import json

from arm_key_lock_cache import CHUNK_FRAMES
from arm_rendered_live_sync import SOURCE_POSITIONS, WARMUP
from arm_rendered_sync_button import RenderedSyncButton
from arm_scratch_release_cache import TAG
from compare_key_lock import ArchiveStretch


class ColdSyncButton(RenderedSyncButton):
    def prime_cache(self, low, high, scheduled, event):
        first = min((voice for voice in scheduled if not voice[1] or voice[0] < voice[1]), key=lambda voice: voice[0])
        start, _, cursor, _ = first
        self.start = start - event
        self.deliver = event + self.delivery_offset
        late = range(cursor // CHUNK_FRAMES, (cursor + 2048) // CHUNK_FRAMES + 1)
        for source in SOURCE_POSITIONS:
            outgoing = range((source - WARMUP - 255) // CHUNK_FRAMES, (source + 2048) // CHUNK_FRAMES + 1)
            assert set(late).isdisjoint(outgoing), (source, late, outgoing)
        self.late_chunks = list(late)
        for chunk in range(low // CHUNK_FRAMES, int(high) // CHUNK_FRAMES + 1):
            if chunk not in late:
                self.cache_block(0, chunk, 1, TAG)

    def render(self, renderers, frame, block):
        if self.late_chunks and frame >= self.deliver:
            self.ready = frame - self.deliver + self.delivery_offset
            for chunk in self.late_chunks:
                self.cache_block(0, chunk, 1, TAG)
            self.late_chunks.clear()
        return super().render(renderers, frame, block)

    def cold_handoff(self, tempo, block, delivery_offset):
        self.delivery_offset = delivery_offset
        _, combined, outgoing, incoming, cue = self.capture(0, (False, True), tempo, True, block)
        assert all(right == cue[0][1] for _, right in cue[:2048])
        first_incoming = next(index for index, (_, right) in enumerate(incoming) if right)
        last_outgoing = max(index for index, (_, right) in enumerate(outgoing) if right)
        silent_runs = [sum(1 for _ in run) for silent, run in groupby(combined[:2048], lambda frame: frame == (0, 0))
                       if silent]
        assert self.ready == delivery_offset and first_incoming >= delivery_offset
        assert last_outgoing in range(505, 514)
        gap = max(silent_runs, default=0)
        assert first_incoming == max(self.start, delivery_offset) + 1
        assert gap == sum(silent_runs) == max(0, first_incoming - last_outgoing - 1)
        minimum_level = min(right for _, right in combined[:2048]) / combined[0][1]
        return dict(tempo=tempo, block=block, requested_delivery=delivery_offset, ready=self.ready,
                    scheduled_fade=self.start, last_outgoing=last_outgoing, first_incoming=first_incoming,
                    minimum_level=minimum_level, longest_silent_run=gap, silent_frames=sum(silent_runs))


def main():
    archive = ArchiveStretch(b"")
    try:
        fixture = ColdSyncButton(archive)
        for values in product((96, 150), (64, 128), (0, 384, 512, 640, 1024)):
            print(json.dumps(fixture.cold_handoff(*values)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
