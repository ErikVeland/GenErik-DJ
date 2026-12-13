"""Replay two TDJ1 Key Lock voice starts on the same mixer clock."""

from itertools import product
import json

from arm_hotcue_launch import arm, beat, get, pair, put
from arm_key_lock_cache import CHUNK_FRAMES
from arm_live_sync_clock import SyncClock
from arm_rendered_live_sync import SOURCE_BPMS
from arm_scratch_release_cache import CLOCK, TAG, words
from compare_key_lock import ArchiveStretch, float_word, word_float


class DualKeyLockPlay(SyncClock):
    def start_both(self, tempo, block, reverse):
        engine, event, outgoing, slots = self.prepare(tempo, True)
        put(CLOCK, *words(event), *words(4 * beat), float_word(tempo))
        for renderer in outgoing:
            arm.mem_write(renderer + 4, bytes(1))
        self.requests.clear()
        self.recording = True
        order = (1, 0) if reverse else (0, 1)
        try:
            for index in order:
                owner = self.voices[index]
                arm.mem_write(owner + 0x4C, bytes(1))
                put(owner + 0x124, float_word(tempo / SOURCE_BPMS[index]))
                self.archive.call(0x1791E0, owner, CLOCK, 4 * beat, 0, stack_args=(2 * beat, 0, 0))
        finally:
            self.recording = False
        renderers = [renderer for renderer in outgoing + slots if get(renderer + 4)[0] & 255]
        renderers.sort(key=lambda renderer: get(renderer + 0x1A8)[0])
        assert [get(renderer + 0x1A8)[0] for renderer in renderers] == [1, 2]
        requests = [(source, cursor, word_float(rate), kind) for source, cursor, rate, kind in self.requests]
        rates = [tempo / SOURCE_BPMS[index] for index in range(2)]
        assert len(requests) == 2 and all(request[3] == 3 for request in requests), requests
        for index in order:
            cursor = pair(*get(renderers[index] + 0xC, 2))
            for chunk in range(cursor // CHUNK_FRAMES - 1, cursor // CHUNK_FRAMES + 3):
                self.cache_block(1, chunk, rates[index], TAG)
        self.prepare_render_context(engine, block)
        audio = [[], []]
        for frame in range(event, event + 512, block):
            for index, renderer in enumerate(renderers):
                put(self.context + 0x38, engine + 0x1C20 + 8 * index, engine + 0x3C20 + 8 * index)
                audio[index].extend(self.render([renderer], frame, block))
        onsets = [next(offset for offset, (_, right) in enumerate(channel) if right) for channel in audio]
        assert onsets == [1, 1], onsets
        assert all(all(right for _, right in channel[1:]) for channel in audio)
        assert len(self.requests) == 2
        return dict(tempo=tempo, callback=block, order=order, first_audible=onsets, cache_requests=requests,
                    output_frames=[pair(*get(renderer + 0x190, 2)) for renderer in renderers])


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = DualKeyLockPlay(archive)
        for inputs in product((96, 150), (64, 128, 512), (False, True)):
            print(json.dumps(replay.start_both(*inputs)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
