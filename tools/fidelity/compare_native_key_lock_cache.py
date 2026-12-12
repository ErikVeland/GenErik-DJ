"""Compare consecutive native Key Lock records with the TDJ1 archive."""

import argparse
import ctypes as C
import json
from pathlib import Path
import wave

import numpy as np

from arm_key_lock_cache import CHUNK_FRAMES, OVERLAP_FRAMES, CacheReplay
from arm_key_lock_phase import fixture_pcm
from arm_key_lock_synthesis import cache_record
from compare_key_lock import ArchiveStretch, RATE, SOURCE_FRAMES
from key_lock_source import rate_geometry


RECORD_FRAMES = CHUNK_FRAMES + OVERLAP_FRAMES
FLOATS = C.POINTER(C.c_float)
READ = C.CFUNCTYPE(C.c_bool, C.c_void_p, C.c_uint64, C.c_uint32, FLOATS)
PCM_UNIT = 2 ** 24


def native_records(library, pcm, start, speed, count):
    lib = C.CDLL(str(library.resolve()))
    lib.tdj_keylock_cache_create.argtypes = [C.c_uint64, C.c_uint64, C.c_double]
    lib.tdj_keylock_cache_create.restype = C.c_void_p
    lib.tdj_keylock_cache_destroy.argtypes = [C.c_void_p]
    lib.tdj_keylock_cache_destroy.restype = None
    lib.tdj_keylock_cache_step.argtypes = [C.c_void_p, READ, C.c_void_p, FLOATS]
    lib.tdj_keylock_cache_step.restype = C.c_int
    track = np.frombuffer(pcm, "<i2").astype(np.float32).reshape(-1, 2) / np.float32(32768)
    output = np.full((RECORD_FRAMES, 2), np.inf, dtype=np.float32)
    pointer = output.ctypes.data_as(FLOATS)
    reads = []

    @READ
    def read(_context, first, frames, destination):
        reads.append((first, frames))
        if len(reads) == 1:
            return False
        if not (0 < frames <= 2048 and first + frames <= len(track)):
            return False
        C.memmove(destination, track[first:first + frames].ctypes.data, frames * 8)
        return True

    cache = lib.tdj_keylock_cache_create(len(track), start, speed)
    assert cache
    records, errors, work = [], 0, 0
    try:
        while len(records) < count:
            before = len(reads)
            status = lib.tdj_keylock_cache_step(cache, read, None, pointer)
            work += 1
            assert work < 1024 and len(reads) <= before + 1
            if status == 1:
                assert np.all(np.isfinite(output))
                records.append(output.copy().T * np.float32(PCM_UNIT))
                output.fill(np.inf)
            else:
                assert status in (-1, 0) and np.all(np.isposinf(output))
                if status == -1:
                    errors += 1
                    assert errors == 1
    finally:
        lib.tdj_keylock_cache_destroy(cache)
    assert errors == 1 and reads[0] == reads[1]
    assert all(left[0] + left[1] == right[0] for left, right in zip(reads[1:], reads[2:]))
    return records, dict(steps=work, max_read_frames=max(frames for _, frames in reads), reads=len(reads),
                         retried_first_span=list(reads[0]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("library", type=Path)
    parser.add_argument("speed", type=float)
    parser.add_argument("fixture", choices=("noise", "tones"), nargs="?")
    parser.add_argument("--wave", type=Path)
    parser.add_argument("--first-chunk", type=int, default=2)
    parser.add_argument("--records", type=int, default=4)
    args = parser.parse_args()
    if (args.fixture is None) == (args.wave is None):
        parser.error("Select a fixture or a WAV excerpt.")
    try:
        geometry = rate_geometry(args.speed)
    except ValueError as error:
        parser.error(str(error))
    if geometry is None:
        parser.error("Use a non-unity speed for stretched records.")
    if args.first_chunk < 0 or args.records < 1:
        parser.error("Use a non-negative first chunk and at least one record.")
    if args.wave:
        with wave.open(str(args.wave), "rb") as source:
            assert (source.getnchannels(), source.getsampwidth(), source.getframerate()) == (2, 2, RATE)
            pcm = source.readframes(SOURCE_FRAMES)
        fixture = args.wave.stem
    else:
        fixture = args.fixture
        pcm = fixture_pcm(fixture)

    archive = ArchiveStretch(pcm)
    replay = CacheReplay(archive)
    reference = []
    try:
        for chunk in range(args.first_chunk, args.first_chunk + args.records):
            ops = [("pre-roll", 0, chunk), ("stretch", 0, chunk)] if chunk == args.first_chunk else None
            replay.read(chunk, args.speed, ops)
            reference.append(cache_record(replay, chunk, args.speed)[1])
    finally:
        replay.close()
        archive.accelerate.close()

    actual, work = native_records(args.library, pcm, args.first_chunk, args.speed, args.records)
    errors = []
    for expected, result in zip(reference, actual, strict=True):
        expected = expected.astype(np.float64)
        error = float(np.linalg.norm(result - expected) / np.linalg.norm(expected))
        assert error < 5e-5, ("native PCM", args.speed, error)
        errors.append(error)
    for left, right in zip(actual, actual[1:]):
        assert np.array_equal(left[:, -OVERLAP_FRAMES:], right[:, :OVERLAP_FRAMES])
    print(json.dumps(dict(fixture=fixture, speed=args.speed, first_chunk=args.first_chunk, records=len(errors),
                          errors=errors, **work), indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
