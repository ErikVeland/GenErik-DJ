"""Replay a playing Hotcue from a locked voice into the archive mixer."""

from itertools import groupby, product
import json
from struct import unpack
import sys

from arm_hotcue_launch import arm, beat, deck, get, message, pair, put, root, voice
from arm_key_lock_cache import CHUNK_FRAMES
from arm_scratch_release_cache import BLOCK, CLOCK, CONTROLLER, SOURCE, TAG, words
from arm_scratch_release_mix import ScratchMix
from compare_key_lock import ArchiveStretch, RATE, float_word, word_float


CUE_TICKS = 20_000_000
CUE_FRAME = 2 * RATE
CAPTURE_BLOCKS = 48
TIMING = root + 0x8640
CUE_LIST = root + 0x8650
CUE = root + 0x8680
REPLY = root + 0x8700
RATE_UPDATE = root + 0x8740
DISPLAY_REPORT = root + 0x8750


class HotcueMix(ScratchMix):
    capture_blocks = CAPTURE_BLOCKS
    max_cache_rate = 1
    warm_floor = TAG * 0.48

    def __init__(self, archive):
        super().__init__(archive)
        self.bridges[0x32D996] = self.pad_slot

    @staticmethod
    def pad_slot(_message, field, output, _unused):
        assert field == 0x27
        put(output, 0)
        return 1

    def source_requests(self):
        return [[source, position, word_float(rate), kind] for source, position, rate, kind in self.requests]

    def pad(self, event, frame):
        put(message, event, 0)
        phase = 4 * beat + round((frame - RATE) * beat / (RATE / 2))
        put(TIMING, CLOCK, phase, 0)
        self.archive.call(0x34780, CONTROLLER, message, TIMING, REPLY)

    def update_mixer_clock(self, context, callback):
        pass

    def measure_replacement(self, blocks, samples, raw_start):
        assert [row["replacement_cursor"] for row in blocks] == [
            raw_start + index * BLOCK for index in range(1, len(blocks) + 1)
        ]
        assert abs(blocks[-1]["minimum"] - TAG) <= 2 and abs(blocks[-1]["maximum"] - TAG) <= 2
        return {}

    def mix_case(self, speed, key_lock, ready, lift, sync=False, flux=False, recovery=False):
        self.install(speed, key_lock)
        allocate = self.archive.allocate
        outgoing, incoming = self.renderer, allocate(0x500)
        for renderer in (outgoing, incoming):
            self.archive.call(0x194030, renderer, 2)
            put(renderer + 0x134, 1 << 24)
            put(renderer + 0x160, 1 << 24)

        context = allocate(0x200)
        left, right, scratch_l, scratch_r, resample_l, resample_r = (allocate(4096 * 4) for _ in range(6))
        put(context, scratch_l, scratch_r, resample_l, resample_r)
        put(context + 0x10, 0x1000, 0, left, right)
        put(context + 0x20, BLOCK, 0)
        put(context + 0x30, left, right, allocate(8), allocate(8))
        put(context + 0x44, float_word(1), 1, float_word(1), float_word(1))

        def render(frame, callback=None):
            put(context + 0x28, *words(frame))
            self.update_mixer_clock(context, callback)
            for buffer in (left, right, scratch_l, scratch_r, resample_l, resample_r):
                arm.mem_write(buffer, bytes(BLOCK * 4))
            self.archive.call(0x194C40, outgoing, context)
            old_pcm = unpack(f"<{BLOCK}i", arm.mem_read(left, 4 * BLOCK))
            if callback is not None:
                self.archive.call(0x194C40, incoming, context)
            mix = unpack(f"<{BLOCK}i", arm.mem_read(left, 4 * BLOCK))
            assert mix == unpack(f"<{BLOCK}i", arm.mem_read(right, 4 * BLOCK))
            return old_pcm, mix

        engine = get(voice + 0x1C8)[0]
        put(engine, CLOCK)
        put(engine + 0x1C, incoming)
        put(engine + 0x6C34, 17)
        arm.mem_write(voice + 0x100, b"\0")
        put(CLOCK, RATE, 0, 4 * beat, 0, float_word(120))
        self.archive.call(0x1791E0, voice, CLOCK, 4 * beat, 0, stack_args=(2 * beat, 0, 0))
        initial = self.source_requests()
        old_position = pair(*get(outgoing + 0xC, 2))
        assert initial == [[SOURCE, old_position, word_float(float_word(speed)) if key_lock else 1, 3]], initial
        for chunk in range(old_position // CHUNK_FRAMES - 1, old_position // CHUNK_FRAMES + 3):
            self.cache_block(int(key_lock), chunk, speed if key_lock else 1, TAG // 2)
        for index in range(5):
            old_pcm, _ = render(RATE + BLOCK * index)
        assert min(old_pcm) > self.warm_floor
        old_before_seek = pair(*get(outgoing + 0xC, 2))

        event = RATE + 5 * BLOCK
        put(CLOCK + 0x24, *words(event))
        self.requests.clear()
        put(self.caches[0] + 0x30C30, 0, 0)
        put(CUE_LIST, CUE)
        put(deck + 0x54, CUE_LIST, CUE_LIST + 4)
        put(CUE + 0x14, CUE_TICKS, 0)
        put(CUE + 0x20, 0)
        arm.mem_write(deck + 0x14, bytes((sync, 0, flux)))
        arm.mem_write(deck + 0xBC, b"\1")
        put(CONTROLLER, deck, 0, 1)
        put(CONTROLLER + 0xD8, -1)
        self.pad(0xA4, event)
        assert get(CONTROLLER + 0xD8)[0] == 0
        requests = self.source_requests()
        raw_start = pair(*get(incoming + 0xC, 2))
        assert get(incoming + 0x1C0)[0] == 18
        assert raw_start == CUE_FRAME - 255
        assert requests == [[SOURCE, raw_start, 1, 3], [SOURCE, CUE_FRAME, 1, 5]]

        first_chunk = raw_start // CHUNK_FRAMES
        # Offer a different tag in the alternate cache before the unity read is ready.
        if key_lock:
            locked_chunk = int(CUE_FRAME / speed) // CHUNK_FRAMES
            for chunk in range(locked_chunk - 2, locked_chunk + 5):
                self.cache_block(1, chunk, speed, TAG * 2)

        capture_blocks = 352 if recovery else self.capture_blocks
        blocks, mixed, control_updates = [], [], []
        for index in range(capture_blocks):
            frame = event + index * BLOCK
            put(CLOCK + 0x24, *words(frame))
            if index == ready:
                past_capture = (raw_start + capture_blocks * BLOCK * self.max_cache_rate) // CHUNK_FRAMES + 2
                for chunk in range(first_chunk - 1, max(first_chunk + 5, past_capture)):
                    self.cache_block(0, chunk, 1, TAG)
            if index == lift:
                self.pad(0xA6, frame)
                assert get(CONTROLLER + 0xD8)[0] == 0xFFFFFFFF
                assert self.source_requests() == requests
                assert arm.mem_read(voice + 0x168, 1)[0] == key_lock
            old_pcm, mix = render(frame, callback=index)
            if recovery and index in (48, 176, 288):
                updated_rate = {48: speed, 176: 1.125, 288: speed}[index]
                put(RATE_UPDATE, float_word(updated_rate))
                self.archive.call(0x17FE18, deck, RATE_UPDATE, CLOCK)
                assert get(voice + 0x124)[0] == float_word(updated_rate)
                control_updates.append({"callback": index, "voice_rate": updated_rate})
            if recovery and index % 6 == 0:
                self.archive.call(0x17F468, deck, CLOCK, DISPLAY_REPORT)
            if recovery:
                assert arm.mem_read(voice + 0x100, 1)[0] == 1
                assert arm.mem_read(voice + 0x168, 1)[0] == key_lock
                assert self.source_requests() == requests
            mixed.extend(mix)
            blocks.append({
                "outgoing_samples": sum(sample != 0 for sample in old_pcm),
                "replacement_samples": sum(before != after for before, after in zip(old_pcm, mix)),
                "replacement_cursor": pair(*get(incoming + 0xC, 2)),
                "minimum": min(mix),
                "maximum": max(mix),
            })

        assert pair(*get(outgoing + 0xC, 2)) > old_before_seek
        assert [row["outgoing_samples"] for row in blocks] == [BLOCK, BLOCK - 1] + [0] * (capture_blocks - 2)
        assert not any(row["replacement_samples"] for row in blocks[:ready])
        assert blocks[ready]["replacement_samples"] > 0
        measurement = self.measure_replacement(blocks, mixed, raw_start)
        assert self.source_requests() == requests
        restart_requests = []
        if recovery:
            for index, row in enumerate(blocks[3:], start=3):
                assert abs(row["minimum"] - TAG) <= 2 and abs(row["maximum"] - TAG) <= 2, (index, row)
            self.archive.call(0x17FEAA, deck)
            assert arm.mem_read(voice + 0x100, 1)[0] == 0
            assert arm.mem_read(voice + 0x168, 1)[0] == 1
            self.requests.clear()
            restart_frame = event + capture_blocks * BLOCK
            put(CLOCK + 0x24, *words(restart_frame))
            self.archive.call(0x1791E0, voice, CLOCK, 8 * beat, 0, stack_args=(2 * beat, 0, 0))
            restart_requests = self.source_requests()
            assert len(restart_requests) == 1, restart_requests
            source, _, rate, kind = restart_requests[0]
            assert (source, rate, kind) == (SOURCE, word_float(float_word(speed)), 3), restart_requests
        longest_silence = max((sum(1 for _ in samples) for silent, samples in groupby(
            mixed, lambda sample: sample == 0) if silent), default=0)
        return {"rate": speed, "key_lock": key_lock, "ready_callback": ready, "lift_callback": lift,
                "sync": sync, "flux": flux,
                "play_requests": initial, "seek_requests": requests, "longest_zero_run": longest_silence,
                "blocks": blocks, "control_updates": control_updates, "restart_requests": restart_requests,
                **measurement}


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = HotcueMix(archive)
        if "--recovery" in sys.argv[2:]:
            cases = [replay.mix_case(speed, 1, 0, 5, sync, flux, recovery=True)
                     for speed, (sync, flux) in product((0.8, 1.25, 1.5), ((False, False), (True, True)))]
        else:
            cases = [replay.mix_case(speed, 1, ready, lift)
                     for speed, ready, lift in product((0.8, 1.25, 1.5), (0, 1, 2, 4), (0, 5))]
            cases.extend(replay.mix_case(speed, 0, ready, 1) for speed, ready in product((0.8, 1.25), (0, 2, 4)))
            cases.extend(replay.mix_case(1.25, 1, 1, 5, sync, flux)
                         for sync, flux in product((False, True), repeat=2))
        expected = {0: 0, 1: 0, 2: 1, 4: 257}
        assert all(case["longest_zero_run"] == expected[case["ready_callback"]] for case in cases)
        print(json.dumps({"sample_rate": RATE, "callback_frames": BLOCK, "cases": cases}, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
