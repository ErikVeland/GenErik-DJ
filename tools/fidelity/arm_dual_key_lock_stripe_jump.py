"""Render two TDJ1 stripe jumps scheduled for the same bar."""

from itertools import product
import json
from struct import unpack_from

from unicorn.arm_const import UC_ARM_REG_SP

from arm_dual_key_lock_play import DualKeyLockPlay
from arm_hotcue_launch import arm, beat, get, pair, put
from arm_key_lock_cache import CHUNK_FRAMES
from arm_rendered_live_sync import SOURCE_BPMS
from arm_scratch_release_cache import CLOCK, TAG, words
from arm_stripe import choose_clock, source_bar
from compare_key_lock import ArchiveStretch, word_float


class DualKeyLockStripeJump(DualKeyLockPlay):
    def capture_play(self, cpu, _address, _size, _context):
        stack = cpu.reg_read(UC_ARM_REG_SP)
        self.play_entry = tuple(pair(*get(stack + offset, 2)) for offset in (0x3C, 0x44))

    def jump_both(self, tempo, block, reverse):
        self.start_both(tempo, block, reverse)
        engine, origin, outgoing, slots = self.layout
        event = origin + 512
        put(CLOCK + 0x24, *words(event))
        tick = self.archive.allocate(8)
        self.archive.call(0x1737C8, tick, CLOCK, *words(event))
        reference = pair(*get(tick, 2))
        self.requests.clear()
        self.descriptors.clear()
        old = [renderer for renderer in outgoing + slots if get(renderer + 4)[0] & 255]
        order = (1, 0) if reverse else (0, 1)
        entries = []
        self.recording = True
        try:
            for index in order:
                source = source_bar((8 + 4 * index) * beat + 101, True)
                deadline = choose_clock(source, reference, 4 * beat, True)
                assert deadline == 8 * beat
                player = self.archive.allocate(0x400)
                slot = self.archive.allocate(8)
                put(player + 0x30, slot, slot + 4)
                put(slot, self.voices[index])
                arm.mem_write(player + 0x14, b"\1")
                put(player + 0x3C, *words(source), *words(round(source * 600_000_000 / (beat * SOURCE_BPMS[index]))))
                self.archive.call(0x181338, player, CLOCK, *words(deadline), stack_args=(0, 0, 0))
                assert self.play_entry == (source, deadline)
                entries.append(self.play_entry)
        finally:
            self.recording = False

        def sort_deck(renderer):
            return get(renderer + 0x1A8)[0]

        old.sort(key=sort_deck)
        new = [renderer for renderer in outgoing + slots if get(renderer + 4)[0] & 255 and renderer not in old]
        new.sort(key=sort_deck)
        assert list(map(sort_deck, new)) == [1, 2]
        requests = [(source, cursor, word_float(rate), kind) for source, cursor, rate, kind in self.requests]
        assert len(requests) == 2 and all(request[3] == 3 for request in requests), requests
        boundaries = [unpack_from("<q", descriptor, 0x14)[0] for descriptor in self.descriptors]
        assert len(boundaries) == 2 and boundaries[0] == boundaries[1]
        boundary = boundaries[0]
        for index, renderer in enumerate(old):
            rate = tempo / SOURCE_BPMS[index]
            start = pair(*get(renderer + 0xC, 2))
            entry = pair(*get(new[index] + 0xC, 2))
            chunks = set(range(start // CHUNK_FRAMES, (start + boundary - event + 512) // CHUNK_FRAMES + 1))
            chunks.update(range(entry // CHUNK_FRAMES - 1, entry // CHUNK_FRAMES + 3))
            for chunk in sorted(chunks):
                self.cache_block(1, chunk, rate, TAG)

        tails, incoming = [[], []], [[], []]
        for frame in range(event, boundary + 512, block):
            for index, (prior, replacement) in enumerate(zip(old, new, strict=True)):
                put(self.context + 0x38, engine + 0x1C20 + index * 8, engine + 0x3C20 + index * 8)
                old_pcm = self.render([prior], frame, block)
                if frame + block <= boundary - 512:
                    assert all(right for _, right in old_pcm)
                else:
                    tails[index].extend((frame + offset, right) for offset, (_, right) in enumerate(old_pcm))
                    new_pcm = self.render([replacement], frame, block)
                    incoming[index].extend((frame + offset, right) for offset, (_, right) in enumerate(new_pcm))
        onset = [next(stamp - boundary for stamp, right in channel if right) for channel in incoming]
        last = [max(stamp - boundary for stamp, right in channel if right) for channel in tails]
        assert onset == [-254, -254] and last == [-1, -1]
        assert all(all(old_sample + new_sample
                       for (_, old_sample), (_, new_sample) in zip(tail, entry, strict=True))
                   for tail, entry in zip(tails, incoming, strict=True))
        return dict(tempo=tempo, callback=block, order=order, entries=entries,
                    deadline=boundary - event, first_entry=onset, last_tail=last, cache_requests=requests)


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = DualKeyLockStripeJump(archive)
        for inputs in product((96, 150), (64, 128, 512), (False, True)):
            print(json.dumps(replay.jump_both(*inputs)), flush=True)
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
