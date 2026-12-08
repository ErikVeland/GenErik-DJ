"""Measure the archived source projection and the replacement's clock boundary."""

import argparse
from dataclasses import asdict
from itertools import product
import json
from pathlib import Path

from arm_hotcue_launch import get, pair
from arm_s2mk2_release_voice import DECK_HANDLERS, ReleaseTiming, S2ReleaseVoice
from compare_key_lock import ArchiveStretch, word_float


class NativeGridRelease(S2ReleaseVoice):
    def bridge(self, cpu, address, size, data):
        if address not in (0x176C00, 0x176368, 0x33164A):
            super().bridge(cpu, address, size, data)


def measure(replay, handler, key_lock, timing):
    outgoing, incoming = replay.launch(handler, True, key_lock, 1, timing)
    assert get(incoming + 0x1C0)[0] == 18
    start = pair(*get(incoming + 0x190, 2))
    assert start == pair(*get(outgoing + 0x198, 2))
    entry = pair(*get(incoming + 0xC, 2))
    source_requests = [(source, position, word_float(rate), kind)
                       for source, position, rate, kind in replay.requests]
    assert [kind for _, _, _, kind in source_requests] == [5, 3]
    target = timing.source_frame + timing.report_age + 512
    assert source_requests[0][1] == target
    assert source_requests[1][1] == entry
    if not timing.synced:
        assert start == round(timing.beat_tick * 22_050 / 4096) + 256
        rate = timing.rate
        expected_entry = target / (rate if key_lock else 1) - 255 / rate
        assert abs(entry - expected_entry) <= 3, (asdict(timing), key_lock, entry, expected_entry)
    return {"timing": asdict(timing), "handler": hex(handler), "key_lock": key_lock,
            "target_source_frame": target, "first_cache_frame": entry, "voice_output_frame": start}


def compare_host(replay, path, verify_projected=False):
    rows = [json.loads(line) for line in path.read_text().splitlines() if line.startswith("{")]
    comparisons = []
    for host in rows:
        # At non-unity synced rates the host fixture varies the source BPM.
        if host["sync"] and host["rate"] != 1:
            continue
        if host["scratch_source"] != 50_000:
            # The projected host probe also checks file edges outside this reference comparison.
            assert verify_projected
            continue
        timing = ReleaseTiming(command_frame=host["output_frame"], beat_tick=round(host["master_beat"] * 4096),
                               rate=host["rate"], synced=host["sync"], flux=host["flux"])
        reference = measure(replay, DECK_HANDLERS[0], host["key_lock"], timing)
        result = {"TDJ1": reference, "GenErik": host}
        if verify_projected and not host["sync"]:
            archive_source = reference["first_cache_frame"] * (host["rate"] if host["key_lock"] else 1)
            result["absolute_source_error_frames"] = abs(archive_source - host["resume_source"])
            assert result["absolute_source_error_frames"] <= 3, result
        comparisons.append(result)
    return comparisons


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--host-capture", type=Path)
    parser.add_argument("--verify-projected", action="store_true")
    args = parser.parse_args()
    if args.verify_projected and not args.host_capture:
        parser.error("--verify-projected requires --host-capture")
    archive = ArchiveStretch(b"")
    try:
        replay = NativeGridRelease(archive)
        cases = []
        for handler, key_lock, source, age, command in product(
            DECK_HANDLERS, (False, True), (0, 50_000, 299_500), (-128, 0, 128, 512), (88_100, 88_400, 92_000),
        ):
            cases.append(measure(replay, handler, key_lock, ReleaseTiming(
                source_frame=source, command_frame=command, report_age=age)))
        phase_cases = []
        for key_lock, tick, rate, sync, flux in product(
            (False, True), (16_383, 16_384, 16_385, 16_432, 16_512, 20_480),
            (0.8, 1, 1.25), (False, True), (False, True),
        ):
            phase_cases.append(measure(replay, DECK_HANDLERS[0], key_lock, ReleaseTiming(
                beat_tick=tick, rate=rate, synced=sync, flux=flux)))
        for first, second in zip(phase_cases[::2], phase_cases[1::2]):
            for key in ("target_source_frame", "first_cache_frame", "voice_output_frame"):
                assert first[key] == second[key]
        reference = [case for case in phase_cases if case["timing"] == asdict(ReleaseTiming(synced=True))]
        assert [(case["first_cache_frame"], case["voice_output_frame"]) for case in reference] == [
            (54_921, 87_945), (43_896, 87_945)]
        comparisons = compare_host(replay, args.host_capture, args.verify_projected) if args.host_capture else []
        if args.verify_projected:
            assert sum("absolute_source_error_frames" in pair for pair in comparisons) == 36
        print(json.dumps({"projection_cases": cases, "phase_cases": phase_cases,
                          "host_comparisons": comparisons}, indent=2))
    finally:
        archive.accelerate.close()


if __name__ == "__main__":
    main()
