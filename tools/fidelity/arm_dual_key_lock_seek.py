"""Replay two ordinary TDJ1 seeks from playing Key Lock voices."""

from itertools import product
import json

from arm_dual_key_lock_play import DualKeyLockPlay
from arm_hotcue_launch import arm, get, pair, put
from arm_key_lock_cache import CHUNK_FRAMES
from arm_scratch_release_cache import CLOCK, TAG, words
from compare_key_lock import ArchiveStretch, word_float


class DualKeyLockSeek(DualKeyLockPlay):
    def seek(self, index, event):
        player = self.archive.allocate(0x400)
        slot = self.archive.allocate(8)
        put(player + 0x30, slot, slot + 4)
        put(slot, self.voices[index])
        location = self.archive.allocate(8)
        put(location, *words((3 + index) * 10_000_000))
        self.archive.call(0x1806F4, player, CLOCK, location, 0, stack_args=(0, 1))

    def seek_both(self, tempo, block, reverse):
        self.start_both(tempo, block, reverse)
        engine, origin, outgoing, slots = self.layout
        event = origin + 512
        output_voices = outgoing + slots
        active = [renderer for renderer in output_voices if get(renderer + 4)[0] & 255]
        self.requests.clear()
        self.descriptors.clear()
        put(CLOCK + 0x24, *words(event))
        order = (1, 0) if reverse else (0, 1)
        self.recording = True
        try:
            for index in order:
                self.seek(index, event)
        finally:
            self.recording = False

        replacements = [renderer for renderer in output_voices if get(renderer + 4)[0] & 255 and renderer not in active]
        replacements.sort(key=lambda renderer: get(renderer + 0x1A8)[0])
        assert [get(renderer + 0x1A8)[0] for renderer in replacements] == [1, 2]
        requests = [(source, cursor, word_float(rate), kind) for source, cursor, rate, kind in self.requests]
        assert len(requests) == 4 and [(request[2], request[3]) for request in requests] == [(1, 3), (1, 5)] * 2
        for renderer in replacements:
            cursor = pair(*get(renderer + 0xC, 2))
            for chunk in range(cursor // CHUNK_FRAMES - 1, cursor // CHUNK_FRAMES + 3):
                self.cache_block(0, chunk, 1, TAG)

        active.sort(key=lambda renderer: get(renderer + 0x1A8)[0])
        tails = [[], []]
        incoming = [[], []]
        for frame in range(event, event + 1024, block):
            for index, (prior, replacement) in enumerate(zip(active, replacements, strict=True)):
                put(self.context + 0x38, engine + 0x1C20 + index * 8, engine + 0x3C20 + index * 8)
                tails[index].extend(self.render([prior], frame, block))
                incoming[index].extend(self.render([replacement], frame, block))
        assert all(all(old[1] + new[1] for old, new in zip(tail, entry, strict=True))
                   for tail, entry in zip(tails, incoming, strict=True))
        assert len(self.requests) == len(requests)
        first_entry = [next(offset for offset, (_, right) in enumerate(channel) if right) for channel in incoming]
        last_tail = [max((offset for offset, (_, right) in enumerate(channel) if right), default=-1)
                     for channel in tails]
        assert first_entry == [1, 1] and last_tail == [254, 254]
        return dict(tempo=tempo, callback=block, order=order, cache_requests=requests,
                    first_entry=first_entry, last_tail=last_tail)


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = DualKeyLockSeek(archive)
        for inputs in product((96, 150), (64, 128, 512), (False, True)):
            print(json.dumps(replay.seek_both(*inputs)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
