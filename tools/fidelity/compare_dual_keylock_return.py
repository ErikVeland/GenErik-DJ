"""Compare two cache-ready archive voices with simultaneous GenErik scratch returns."""

import argparse
from csv import DictReader
from itertools import product
import json
from pathlib import Path
from struct import pack
import subprocess

from arm_hotcue_launch import arm, put
from arm_s2mk2_keylock_audio import MusicalScratch, source_pcm, stretched_chunks, rms
from arm_s2mk2_active_loop import signed_remainder
from compare_key_lock import ArchiveStretch


class PreparedPair(MusicalScratch):
    def measure_pair(self, block, speed, duplicate):
        self.duplicate = duplicate
        self.clone = None
        return self.measure_loop(44370, block, 0, False, True, 8, speed, True)

    def capture(self, start, block, callbacks):
        if self.duplicate and not self.held and self.clone is None:
            self.clone = self.archive.allocate(0x500)
            arm.mem_write(self.clone, bytes(arm.mem_read(self.resumed, 0x500)))
            put(self.mixer + 0x24, self.clone)
            self.voice_names[self.clone] = "other_resume"
        return super().capture(start, block, callbacks)


def archive_cases():
    mono = source_pcm(False)
    data = pack(f"<{len(mono) * 2}h", *(sample for value in mono for sample in (value, value)))
    archive = ArchiveStretch(data)
    archive.imports[0x5D05CC] = signed_remainder
    rates = (0.75, 1.25)
    probe = PreparedPair(archive, (mono, mono), {speed: stretched_chunks(archive, speed) for speed in rates}, False)
    try:
        for block, speed in product((64, 96, 128, 256), rates):
            single = probe.measure_pair(block, speed, False)
            dual = probe.measure_pair(block, speed, True)
            assert (single["resume"], single["deadline"]) == (dual["resume"], dual["deadline"])
            for original, pair_output in zip(single["after"], dual["after"], strict=True):
                assert original["cursors"]["resume"] == pair_output["cursors"]["resume"] == pair_output["cursors"]["other_resume"]
            error = max(abs(pair_sample - 2 * orig_sample)
                        for a, b in zip(single["after"], dual["after"], strict=True)
                        for orig_sample, pair_sample in zip(a["mixed"], b["mixed"], strict=True))
            assert error <= 1, (block, speed, error)
            first_read = dual["after"][0]["reads"]
            assert next(f for voice, f in first_read if voice == "resume") == next(
                f for voice, f in first_read if voice == "other_resume")
            yield dict(block=block, speed=speed, combined_error=error, initial_cache_reads=first_read)
    finally:
        probe.close()
        archive.accelerate.close()


def native_render(path, rate, block, mask, streamed, delay, audible, change=0, route=0):
    args = [str(path), *map(str, (rate, block, mask, streamed, delay, audible))]
    if change or route:
        args.append(str(change))
    if route:
        args.append(str(route))
    pcm = subprocess.check_output(args, text=True)
    rows = list(DictReader(pcm.splitlines()))
    assert len(rows) == 8 * block
    return rows


def native_cases(path):
    for rate, block, partial in product((44100, 48000), (64, 96, 128, 256, 512), (False, True)):
        delay = block // 2 if partial else 0
        renders = {}
        for mask, audible in ((0, 2), (2, 2), (3, 2), (1, 1), (3, 1)):
            rows = native_render(path, rate, block, mask, 0, delay, audible)
            assert rows == native_render(path, rate, block, mask, 1, delay, audible)
            renders[mask, audible] = rows
        dry, only_b, both = (renders[mask, 2] for mask in (0, 2, 3))
        only_a, both_a = (renders[mask, 1] for mask in (1, 3))
        prime_masks = [int(row["prime_mask"]) for row in both[::block]]
        expected = [1, 2] if block <= 128 else [3, 0]
        assert prime_masks[:2] == expected and not any(prime_masks[2:]), (rate, block, delay, prime_masks)
        for i in range(len(both)):
            assert {(rows[i]["source_a"], rows[i]["source_b"]) for rows in renders.values()} == {
                (both[i]["source_a"], both[i]["source_b"])}
        def difference(reference, lane, first, end):
            return [float(x[lane]) - float(y[lane]) for x, y in zip(both[first:end], reference[first:end])]
        a_error = max(abs(float(x["left"]) - float(y["left"])) for x, y in zip(both_a, only_a))
        b_wet_error = rms(difference(only_b, "right", delay, block))
        b_dry_error = max(map(abs, difference(dry, "right", delay, block)))
        assert a_error < 2e-6
        if block <= 128:
            assert b_wet_error > 1e-3 and b_dry_error < 2e-6
            assert both[block]["prime_b"] == both[0]["source_b"]
        else:
            assert b_wet_error < 2e-6 and b_dry_error > 1e-3
        yield dict(rate=rate, block=block, delay=delay, prime_masks=prime_masks,
                   bypass_frames=block - delay if block <= 128 else 0,
                   a_error=a_error, b_wet_error=b_wet_error, b_dry_error=b_dry_error)


def prepared_cases(path):
    for rate, block, wait in product((44100, 48000), (64, 96, 128), (1, 1.5, 2)):
        delay = int(block * wait)
        for audible in (1, 2):
            both = native_render(path, rate, block, 3, 0, delay, audible)
            streamed = native_render(path, rate, block, 3, 1, delay, audible)
            solo = native_render(path, rate, block, audible, 0, delay, audible)
            assert both == streamed
            assert [int(row["prime_count"]) for row in both[::block]] == [
                int(i in (0, delay // block)) for i in range(8)]
            primes = [int(row["prime_mask"]) for row in both[::block]]
            assert primes[0] == 2 and primes[delay // block] == 1, (rate, block, delay, primes)
            assert both[0]["prime_b"] == solo[delay]["prime_b"] or audible == 1
            for a, s in zip(both, solo, strict=True):
                assert (a["left"], a["right"], a["source_a"], a["source_b"]) == (
                    s["left"], s["right"], s["source_a"], s["source_b"]), (rate, block, delay, audible, a, s)
            yield dict(rate=rate, block=block, delay=delay, audible=audible, prime_masks=primes)
    for rate, block, change in product((44100, 48000), (64, 96, 128), (1, 2)):
        delay = block + block // 2
        both = native_render(path, rate, block, 3, 0, delay, 2, change)
        assert both == native_render(path, rate, block, 3, 1, delay, 2, change)
        primes = [int(row["prime_mask"]) for row in both[::block]]
        assert primes[:3] == ([2, 1, 2] if change == 1 else [2, 1, 0])
        if change == 1:
            assert both[block * 2]["prime_b"] == both[block]["source_b"]
            assert both[0]["prime_b"] != both[block * 2]["prime_b"]
        else:
            assert all(float(row["left"]) == float(row["right"]) == 0 for row in both)
        yield dict(rate=rate, block=block, delay=delay, change=change, prime_masks=primes)

    for rate, block in product((44100, 48000), (64, 96, 128)):
        delay = 2 * block
        both = native_render(path, rate, block, 3, 0, delay, 2, 1)
        assert both == native_render(path, rate, block, 3, 1, delay, 2, 1)
        solo = native_render(path, rate, block, 2, 0, delay, 2, 1)
        primes = [int(row["prime_mask"]) for row in both[::block]]
        assert primes == [2, 2, 1, 0, 0, 0, 0, 0]
        assert all((a["left"], a["right"], a["source_b"]) == (b["left"], b["right"], b["source_b"])
                   for a, b in zip(both, solo, strict=True))
        yield dict(rate=rate, block=block, delay=delay, change=1, prime_masks=primes)


def audible_priority_cases(path):
    routes = (
        ("volume_b", 1, 2, 2),
        ("crossfader_a", 2, 3, 1),
        ("crossfader_b", 3, 3, 2),
        ("a_cued", 4, 3, 1),
        ("master_in_headphones", 5, 3, 2),
        ("moving_crossfader", 6, 3, 1),
        ("no_cue_bus", 7, 3, 2),
        ("cue_volume_zero", 8, 3, 2),
        ("both_master", 9, 3, 1),
        ("sharp_crossfader_b", 10, 3, 2),
        ("a_bypasses_crossfader", 11, 3, 1),
    )
    for rate, block, partial, (name, route, audible, preferred) in product(
        (44100, 48000), (64, 96, 128), (False, True), routes
    ):
        delay = block // 2 if partial else 0
        pair = native_render(path, rate, block, 3, 0, delay, audible, route=route)
        assert pair == native_render(path, rate, block, 3, 1, delay, audible, route=route)
        masks = [int(row["prime_mask"]) for row in pair[::block]]
        assert masks == [preferred, 3 - preferred, 0, 0, 0, 0, 0, 0], (name, rate, block, delay, masks)
        if name not in ("a_cued", "moving_crossfader", "both_master", "a_bypasses_crossfader"):
            solo = native_render(path, rate, block, preferred, 0, delay, audible, route=route)
            for a, b in zip(pair, solo, strict=True):
                for key in ("left", "right", "source_a", "source_b", "cue_left", "cue_right"):
                    assert float(a[key]) == float(b[key]), (name, key, a, b)
        if name == "a_cued":
            solo = native_render(path, rate, block, preferred, 0, delay, audible, route=route)
            assert any(float(row["cue_left"]) for row in pair)
            assert [(float(row["cue_left"]), float(row["cue_right"])) for row in pair] == [
                (float(row["cue_left"]), float(row["cue_right"])) for row in solo]
        yield dict(rate=rate, block=block, delay=delay, route=name, prime_masks=masks)
    for rate, block in product((44100, 48000), (64, 96, 128)):
        retriggered = native_render(path, rate, block, 3, 0, 0, 3, change=3, route=3)
        assert retriggered == native_render(path, rate, block, 3, 1, 0, 3, change=3, route=3)
        masks = [int(row["prime_mask"]) for row in retriggered[::block]]
        assert masks == [2, 1, 2, 0, 0, 0, 0, 0], (rate, block, masks)
        yield dict(rate=rate, block=block, delay=0, route="older_return", prime_masks=masks)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--native", required=True, type=Path)
    parser.add_argument("--prepared", action="store_true")
    parser.add_argument("--audible-priority", action="store_true")
    args = parser.parse_args()
    if args.prepared or args.audible_priority:
        cases = audible_priority_cases(args.native) if args.audible_priority else prepared_cases(args.native)
        for case in cases:
            print(json.dumps(case), flush=True)
        return
    for case in native_cases(args.native):
        print(json.dumps(dict(engine="native", **case)), flush=True)
    for case in archive_cases():
        print(json.dumps(dict(engine="archive", **case)), flush=True)


if __name__ == "__main__":
    main()
