"""Replay the TDJ1 Key Lock toggle with prepared caches and an optional active loop."""

from itertools import product
import json
from struct import unpack
import sys

from arm_hotcue_launch import arm, beat, deck, get, pair, put, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_s2mk2_active_loop import signed_remainder
from arm_scratch_release_cache import CLOCK, TAG, words
from arm_scratch_release_mix import ScratchMix
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float


class KeyLockHandoff(ScratchMix):
    def run(self, size, speed, enable, loop=False, *, capture=False, toggle=True):
        self.install(speed, int(not enable))
        allocate = self.archive.allocate
        old, new = self.renderer, allocate(0x500)
        engine = get(voice + 0x1C8)[0]
        put(engine, CLOCK)
        put(engine + 0x1C, new)
        put(engine + 0x6C34, 17)
        for renderer in (old, new):
            self.archive.call(0x194030, renderer, 2)
            put(renderer + 0x134, 1 << 24)
            put(renderer + 0x160, 1 << 24)
        arm.mem_write(voice + 0x100, b"\0")
        arm.mem_write(deck + 0x18, bytes((int(not enable),)))
        put(CLOCK, RATE, 0, 4 * beat, 0, float_word(120))
        if loop:
            self.archive.call(0x179638, voice, CLOCK, 4 * beat, 0,
                              stack_args=(2 * beat, 0, 3 * beat, 0, 3 * beat - 128, 0))
        else:
            self.archive.call(0x1791E0, voice, CLOCK, 4 * beat, 0, stack_args=(2 * beat, 0, 0))
        replacement_rate = speed if enable else 1
        chunk = pair(*get(old + 0xC, 2)) // CHUNK_FRAMES
        old_bank = int(not enable)
        start_source = pair(*get(old + 0xC, 2)) * (speed if old_bank else 1)
        old_bounds = [pair(*get(old + offset, 2)) for offset in (0x1C, 0x24)]
        first_chunk, last_chunk = (
            (old_bounds[0] // CHUNK_FRAMES - 1, old_bounds[1] // CHUNK_FRAMES + 2)
            if loop else (chunk - 2, chunk + 20)
        )
        for index in range(first_chunk, last_chunk):
            self.cache_block(old_bank, index, speed if old_bank else 1, TAG if old_bank else TAG // 2)

        context = allocate(0x200)
        buffers = [allocate(4096 * 4) for _ in range(6)]
        left, right, scratch_l, scratch_r, resample_l, resample_r = buffers
        put(context, scratch_l, scratch_r, resample_l, resample_r)
        put(context + 0x10, 0x1000, 0, left, right)
        put(context + 0x20, size, 0)
        reports = (engine + 0x1C20, engine + 0x3C20) if loop else (allocate(8), allocate(8))
        put(context + 0x30, left, right, *reports)
        put(context + 0x44, float_word(1), 1, float_word(1), float_word(1))
        pcm = ([], [])

        def render(frame, replacement=False):
            put(context + 0x28, *words(frame))
            for buffer in buffers:
                arm.mem_write(buffer, bytes(size * 4))
            self.archive.call(0x194C40, old, context)
            outgoing = unpack(f"<{size}i", arm.mem_read(left, size * 4))
            if replacement:
                self.archive.call(0x194C40, new, context)
            mixed = unpack(f"<{size}i", arm.mem_read(left, size * 4))
            if capture:
                pcm[0].extend(mixed)
                pcm[1].extend(unpack(f"<{size}i", arm.mem_read(right, size * 4)))
            return outgoing, [combined - prior for combined, prior in zip(mixed, outgoing)]

        for frame in range(RATE, RATE + size * 6, size):
            old_pcm, _ = render(frame)
        if not capture:
            assert min(old_pcm) > TAG * 0.48, min(old_pcm)
        event = RATE + size * 6
        event_source = pair(*get(old + 0xC, 2)) * (speed if old_bank else 1)
        expected_delay = 27170 if enable else 1024
        if not toggle:
            end = event + expected_delay + size * 4 + 1
            for frame in range(event, end, size):
                render(frame)
            return dict(pcm=pcm, start_source=start_source, event_source=event_source)
        put(CLOCK + 0x24, *words(event))
        self.requests.clear()
        self.archive.call(0x186728, deck, CLOCK)
        assert arm.mem_read(deck + 0x18, 1)[0] == enable
        assert arm.mem_read(voice + 0x168, 1)[0] == enable
        handoff = pair(*get(new + 0x190, 2))
        assert handoff == pair(*get(old + 0x198, 2))
        delay = handoff + 255 - event
        assert delay == expected_delay, (delay, self.requests)
        replacement_start = pair(*get(new + 0xC, 2))
        new_bounds = [pair(*get(new + offset, 2)) for offset in (0x1C, 0x24)]
        requests = [replacement_start, new_bounds[0]] if loop else [replacement_start]
        assert [(position, rate, kind) for _, position, rate, kind in self.requests] == [
            (position, float_word(replacement_rate), 3) for position in requests
        ], self.requests
        chunk = replacement_start // CHUNK_FRAMES
        first_chunk, last_chunk = (
            (new_bounds[0] // CHUNK_FRAMES - 1, new_bounds[1] // CHUNK_FRAMES + 2)
            if loop else (chunk - 1, chunk + 4)
        )
        for index in range(first_chunk, last_chunk):
            self.cache_block(int(enable), index, replacement_rate, TAG if enable else TAG // 2)
        outgoing, incoming = [], []
        wraps = [[], []]
        previous = [pair(*get(renderer + 0xC, 2)) for renderer in (old, new)]
        for frame in range(event, handoff + size * 4 + 256, size):
            prior, replacement = render(frame, True)
            if loop:
                for index, renderer in enumerate((old, new)):
                    cursor = pair(*get(renderer + 0xC, 2))
                    if cursor < previous[index]:
                        wraps[index].append([frame - event, previous[index], cursor])
                    previous[index] = cursor
            outgoing.extend(prior)
            incoming.extend(replacement)
        first_new = next(index for index, sample in enumerate(incoming) if sample)
        last_old = max(index for index, sample in enumerate(outgoing) if sample)
        if not loop and not capture:
            assert first_new == delay - 254 and last_old == delay - 1, (first_new, last_old)
            assert all(outgoing[:delay]) and all(incoming[first_new:])
        assert first_new < last_old, (first_new, last_old)
        result = dict(size=size, speed=speed, enable=enable, delay=delay,
                    first_new=first_new, last_old=last_old,
                    outgoing=outgoing[first_new-2:last_old+3],
                    incoming=incoming[first_new-2:last_old+3],
                    requests=[[source, frame, word_float(rate), kind]
                              for source, frame, rate, kind in self.requests])
        if loop:
            assert all(arm.mem_read(renderer + 0x1BC, 1) == b"\1" for renderer in (old, new))
            for bounds, rate, cursor_wraps in zip((old_bounds, new_bounds), (speed if old_bank else 1, replacement_rate),
                                                   wraps):
                assert bounds == [int(frame / rate) for frame in (44100, 66150)], bounds
                assert all(bounds[0] <= cursor < bounds[1] for _, _, cursor in cursor_wraps), cursor_wraps
            silent = sum(a == b == 0 for a, b in zip(outgoing, incoming))
            assert silent == 0
            result.update(old_bounds=old_bounds, new_bounds=new_bounds, wraps=wraps, silent_frames=silent)
        if capture:
            result.update(pcm=pcm, start_source=start_source, event_source=event_source)
        return result


if __name__ == "__main__":
    archive = ArchiveStretch(b"")
    try:
        put(0x798098, archive.allocate(16))
        put(get(0x798098)[0], 3)
        replay = KeyLockHandoff(archive)
        archive.imports[0x5D05CC] = signed_remainder
        print(json.dumps([replay.run(*case, loop="--loops" in sys.argv[2:])
                          for case in product((64, 128), (0.8, 1.25), (False, True))]))
    finally:
        archive.accelerate.close()
