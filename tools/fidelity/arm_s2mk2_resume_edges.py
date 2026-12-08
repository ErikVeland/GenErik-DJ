"""Render S2 MK2 releases against the available audio at the two file edges."""

import argparse
from itertools import product
import json
from pathlib import Path

from unicorn import UC_HOOK_CODE

from arm_hotcue_launch import arm, get, pair, regs
from arm_key_lock_cache import CHUNK_FRAMES
from arm_s2mk2_release_voice import ReleaseTiming
from arm_s2mk2_resume_callback import CallbackRelease
from arm_scratch_release_cache import TAG
from compare_key_lock import ArchiveStretch


FILE_FRAMES = 300_000


class FileEdgeRelease(CallbackRelease):
    file_frames = FILE_FRAMES

    def prepare(self, playing, key_lock, timing):
        outgoing, self.incoming = super().prepare(playing, key_lock, timing)
        return outgoing, self.incoming

    def render_release(self, *args, **kwargs):
        reads = []
        rendering_incoming = False

        def trace(cpu, address, _size, _data):
            nonlocal rendering_incoming
            if address == 0x194C40:
                rendering_incoming = cpu.reg_read(regs[0]) == self.incoming
            elif rendering_incoming:
                reads.append(pair(cpu.reg_read(regs[1]), cpu.reg_read(regs[2])))

        hooks = [arm.hook_add(UC_HOOK_CODE, trace, begin=at, end=at) for at in (0x194C40, 0x197DA6)]
        try:
            result = super().render_release(*args, **kwargs)
        finally:
            for hook in hooks:
                arm.hook_del(hook)
        result["first_nonnegative_read"] = next((frame for frame in reads if frame >= 0), None)
        return result

    def prepare_incoming(self, entry, timing, key_lock):
        cache_index = int(key_lock)
        rate = timing.rate if key_lock else 1
        cache_end = int(self.file_frames / rate)
        first = max(0, entry // CHUNK_FRAMES - 2)
        end = min(cache_end // CHUNK_FRAMES + 1, entry // CHUNK_FRAMES + 6)
        for chunk in range(first, end):
            self.cache_block(cache_index, chunk, rate, TAG)
            cache = self.caches[cache_index]
            slot = get(cache + 0x30B94)[0] - 1
            record = cache + 0x25000 + slot * 0x30
            length = get(record + 0x1C)[0]
            valid = min(length, cache_end - chunk * CHUNK_FRAMES)
            if valid < length:
                address = get(record + 8)[0]
                arm.mem_write(address + valid * 4, bytes((length - valid) * 4))


def measure(replay, synced, keylock, rate, source, block, delay, *, early=False):
    timing = ReleaseTiming(source_frame=source, synced=synced, rate=rate,
                           command_frame=98_945 if early else 88_400, beat_tick=18_432 if early else 16_384)
    result = replay.render_release(timing, keylock, block, delay, callbacks=10)
    rows = result["blocks"]
    first_incoming = next((row["first_incoming_sample"] for row in rows if row["first_incoming_sample"] is not None), None)
    first = max(result["first_callback"], result["planned_boundary"])
    ahead = first - result["first_callback"]
    result.update(first_audible_incoming=first_incoming, silent_samples=sum(row["silent_samples"] for row in rows),
                  ahead=ahead)
    entry = result["planned_cache_frame"]
    if entry < 0:
        step = 1 if keylock else rate
        lead_in = 0
        while entry + lead_in * step < 0:
            lead_in += min(128, block - (ahead + lead_in) % block)
        assert first_incoming == first + lead_in + 1, result
        result["lead_in"] = lead_in
    elif entry >= int(FILE_FRAMES / (rate if keylock else 1)):
        assert first_incoming is None and result["silent_samples"] > 0, result
    else:
        assert first_incoming == first + 1, result
    return result


def compare_host(cases, capture):
    heads = {(case["block_frames"], case["timing"]["rate"], case["key_lock"], case["ahead"]): case
             for case in cases if case["planned_cache_frame"] < 0 and case["timing"]["source_frame"] == 0}
    comparisons = []
    for row in map(json.loads, capture.read_text().splitlines()):
        case = heads[row["block"], row["rate"], bool(row["keylock"]), row["ahead"]]
        assert row["lead_in"] == case["lead_in"], (case, row)
        archive_entry = case["first_nonnegative_read"] * (row["rate"] if row["keylock"] else 1)
        row["archive_source_entry"] = archive_entry
        row["source_error"] = abs(row["entry"] - archive_entry)
        assert row["source_error"] <= 2, (case, row)
        comparisons.append(row)
    assert len(comparisons) == 61
    return comparisons


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--host-capture", type=Path)
    args = parser.parse_args()
    archive = ArchiveStretch(b"")
    try:
        replay = FileEdgeRelease(archive)
        matrix = product((False, True), (False, True), (1, 1.25), (0, 250, 6000, 299500, 299900),
                         (64, 128, 256), (0, 127))
        cases = [measure(replay, *inputs) for inputs in matrix]
        for keylock, rate, block in product((False, True), (0.8, 1, 1.25), (64, 96, 127, 160, 192, 256)):
            cases.append(measure(replay, True, keylock, rate, 0, block, 0))
        for keylock, rate, block in product((False, True), (0.8, 1, 1.25), (64, 128, 160, 256)):
            cases.append(measure(replay, True, keylock, rate, 0, block, 0, early=True))
        comparisons = compare_host(cases, args.host_capture) if args.host_capture else []
        print(json.dumps(dict(cases=cases, host_comparisons=comparisons), indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
