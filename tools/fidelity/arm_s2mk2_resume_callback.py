"""Render TDJ1's scratch handoff after the control command becomes visible."""

from dataclasses import asdict
from itertools import product
import json
from struct import unpack

from arm_hotcue_launch import arm, get, pair, put
from arm_key_lock_cache import CHUNK_FRAMES
from arm_s2mk2_release_voice import DECK_HANDLERS, ReleaseTiming
from arm_s2mk2_resume_position import NativeGridRelease
from arm_scratch_release_cache import TAG, words
from compare_key_lock import ArchiveStretch, float_word


class CallbackRelease(NativeGridRelease):
    def capture(self, timing, key_lock, block, callback_delay):
        result = self.render_release(timing, key_lock, block, callback_delay)
        blocks = result["blocks"]
        onset = next(row["first_incoming_sample"] for row in blocks if row["first_incoming_sample"] is not None)
        onset_block = next(row for row in blocks if row["first_incoming_sample"] is not None)
        first = result["first_callback"]
        boundary = result["planned_boundary"]
        assert onset == max(first, boundary) + 1
        assert onset_block["incoming_before"] == result["planned_cache_frame"]
        assert all(row["silent_samples"] == 0 for row in blocks)
        assert all(row["outgoing_samples"] == 0 for row in blocks if row["output"] >= max(first, boundary) + 256)
        result["first_audible_incoming"] = onset
        return result

    def prepare_incoming(self, entry, timing, key_lock):
        for chunk in range(entry // CHUNK_FRAMES - 1, entry // CHUNK_FRAMES + 6):
            self.cache_block(int(key_lock), chunk, timing.rate if key_lock else 1, TAG)

    def render_release(self, timing, key_lock, block, callback_delay, callbacks=4):
        outgoing, incoming = self.prepare(True, key_lock, timing)
        allocate = self.archive.allocate
        context = allocate(0x200)
        left, right, *scratch = (allocate(4096 * 4) for _ in range(6))
        put(context, *scratch)
        put(context + 0x10, 0x1000, 0, left, right)
        put(context + 0x20, block, 0)
        put(context + 0x30, left, right, allocate(8), allocate(8))
        for chunk in range(31_000 // CHUNK_FRAMES, 40_000 // CHUNK_FRAMES + 1):
            self.cache_block(0, chunk, 1, TAG // 2)

        def render(frame, release=False):
            for buffer in (left, right, *scratch):
                arm.mem_write(buffer, bytes(4 * block))
            put(context + 0x28, *words(frame))
            put(context + 0x44, float_word(0.5), 1, 0, 0x3FCE3175)
            self.archive.call(0x194C40, outgoing, context)
            old = unpack(f"<{block}i", arm.mem_read(left, 4 * block))
            if release:
                self.archive.call(0x194C40, incoming, context)
            mixed = unpack(f"<{block}i", arm.mem_read(left, 4 * block))
            assert mixed == unpack(f"<{block}i", arm.mem_read(right, 4 * block))
            return old, mixed

        first = timing.command_frame + callback_delay
        for index in range(-8, 0):
            _, warm = render(first + index * block)
        assert min(warm) > 0
        self.dispatch(DECK_HANDLERS[0], 1)
        boundary = pair(*get(incoming + 0x190, 2))
        entry = pair(*get(incoming + 0xC, 2))
        assert get(incoming + 0x1C0)[0] == 18
        assert boundary == pair(*get(outgoing + 0x198, 2))
        self.prepare_incoming(entry, timing, key_lock)

        blocks = []
        for frame in range(first, max(first, boundary) + callbacks * block, block):
            before = pair(*get(incoming + 0xC, 2))
            old, mixed = render(frame, True)
            after = pair(*get(incoming + 0xC, 2))
            changed = [index for index, pair in enumerate(zip(old, mixed)) if pair[0] != pair[1]]
            outgoing_count = sum(x != 0 for x in old)
            blocks.append({"output": frame, "incoming_before": before, "incoming_after": after,
                           "first_incoming_sample": frame + changed[0] if changed else None,
                           "last_incoming_sample": frame + changed[-1] if changed else None,
                           "outgoing_samples": outgoing_count, "peak": max(mixed),
                           "last_outgoing_sample": max((frame + i for i, x in enumerate(old) if x), default=None),
                           "last_audible_sample": max((frame + i for i, x in enumerate(mixed) if x), default=None),
                           "silent_samples": sum(x == 0 for x in mixed)})
        return {"timing": asdict(timing), "key_lock": key_lock, "block_frames": block,
                "first_callback": first, "planned_boundary": boundary, "planned_cache_frame": entry,
                "blocks": blocks}


def main():
    archive = ArchiveStretch(b"")
    try:
        replay = CallbackRelease(archive)
        cases = [
            replay.capture(ReleaseTiming(synced=sync, flux=flux, rate=rate), locked, block, delay)
            for sync, flux, locked, rate, block, delay in product(
                (False, True), (False, True), (False, True), (1, 1.25), (64, 128, 256), (0, 63, 127, 255))
        ]
        print(json.dumps({"cases": cases}, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
