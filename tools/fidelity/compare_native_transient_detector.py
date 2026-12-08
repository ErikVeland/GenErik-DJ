"""Compare the compiled GenErik transient detector with saved TDJ1 stereo results."""

from argparse import ArgumentParser
from hashlib import sha256
import json
from pathlib import Path
from struct import pack
import subprocess
import tempfile

from arm_transient_detector import kick_train


def compare(executable, path, expected):
    pcm = path.read_bytes()
    assert sha256(pcm).hexdigest() == expected["input_sha256"], path
    block = expected["block_frames"]
    observed = json.loads(subprocess.run([executable, path, str(block)], stdout=subprocess.PIPE, check=True).stdout)
    records = expected["records"]
    events = observed["events"]
    same_times = [event["seconds"] for event in events] == [record[0] for record in records]
    max_weight_error = max((abs(event["weight"] - record[1]) for event, record in zip(events, records)), default=0)
    grid = observed.get("grid")
    reference_grid = expected["grid_commit"]
    same_grid = grid is not None and (
        pack("<f", grid["bpm"]), grid["anchorTicks"]
    ) == (pack("<f", reference_grid["bpm"]), reference_grid["anchor_ticks"])
    return {
        "source": path.name,
        "block_frames": block,
        "source_frames": len(pcm) // 4,
        "native_event_count": len(events),
        "archive_event_count": len(records),
        "same_times": same_times,
        "max_weight_error": max_weight_error,
        "same_grid": same_grid,
        "detector_nanoseconds": observed["detectorNanoseconds"],
        "matched": same_times and max_weight_error < 0.000002 and same_grid,
    }


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("native_probe", type=Path)
    parser.add_argument("reference", type=Path)
    parser.add_argument("--pcm", type=Path, action="append", default=[])
    args = parser.parse_args()
    executable = args.native_probe.resolve()
    reference = json.loads(args.reference.read_text())
    results = []
    if reference["synthetic"]:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "synthetic.s16le"
            samples = kick_train([0.75 + index * 0.5 for index in range(7)], 44100)
            path.write_bytes(b"".join(pack("<hh", round(sample * 30000), round(sample * 21000)) for sample in samples))
            results.extend(compare(executable, path, case) for case in reference["synthetic"])
    if args.pcm:
        results.extend(compare(executable, excerpt, case)
                       for excerpt, case in zip(args.pcm, reference["music_excerpts"], strict=True))
    if not results:
        parser.error("Provide PCM for the reference music excerpts.")
    print(json.dumps(results, indent=2))
    return int(any(not result["matched"] for result in results))


if __name__ == "__main__":
    raise SystemExit(main())
