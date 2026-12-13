#!/usr/bin/env python3
"""Check a staged saved-loop change against closed Serato MP3 and SQLite captures."""

import argparse
from contextlib import closing
from dataclasses import asdict
from hashlib import sha256
import json
from pathlib import Path
import re
import sqlite3

from check_mp3_tag_update import MP3TagCheckError, file_state, read_exact, read_id3_tag, verify_tag_update
from compare_serato_capture import DATABASES
from prepare_serato_loop_probe import (
    LEGACY_BYTES, LEGACY_MARKERS, MARKERS2, MAX_TAG_BYTES, SeratoLoopProbeError, decode_markers2, edit_saved_loop,
)
from sqlite_capture import SQLiteCaptureError, capture_state, file_digest, open_snapshot


LOOP_OBJECTS = {MARKERS2: MAX_TAG_BYTES, LEGACY_MARKERS: LEGACY_BYTES}


class SeratoLoopReadbackError(ValueError):
    """The captures cannot verify the intended same-track loop edit."""


def capture_files(folder, relative_track):
    root = folder.resolve()
    files = {name: (root / name).resolve() for name in DATABASES}
    files["mp3"] = (root / relative_track).resolve()
    if any(not file.is_relative_to(root) or not file.is_file() for file in files.values()):
        raise SeratoLoopReadbackError("Keep both SQLite copies and the MP3 at its relative track path in each capture.")
    return files


def read_row_id(database, portable_id):
    with closing(open_snapshot(database)) as connection:
        layout = list(connection.execute("PRAGMA main.table_xinfo(asset)"))
        primary_key = [(row[1], row[2].strip().upper()) for row in layout if row[5]]
        if primary_key != [("id", "INTEGER")]:
            raise SeratoLoopReadbackError(f"Use an integer asset primary key in {database.name}.")
        rows = list(connection.execute(
            "SELECT id, portable_id FROM main.asset NOT INDEXED WHERE portable_id = ? COLLATE NOCASE LIMIT 2",
            (portable_id,),
        ))
        if len(rows) != 1 or rows[0][1] != portable_id or type(rows[0][0]) is not int:
            raise SeratoLoopReadbackError(f"Find one matching track with this exact path in {database.name}.")
        return rows[0][0]


def read_markers(path):
    with path.open("rb") as file:
        tag = read_id3_tag(file, file_state(file)[0], set(LOOP_OBJECTS))
        if tag.named_payloads.keys() != LOOP_OBJECTS.keys():
            raise SeratoLoopReadbackError("Both mirrored Serato markers must be present.")
        payloads = []
        for name, limit in LOOP_OBJECTS.items():
            offset, length = tag.named_payloads[name]
            if length > limit:
                raise SeratoLoopReadbackError("A Serato markers payload exceeds its supported size.")
            file.seek(offset)
            payloads.append(read_exact(file, length))
        return tuple(payloads)


def mp3_state(path):
    state = path.stat()
    return state.st_dev, state.st_ino, state.st_size, state.st_mtime_ns, state.st_ctime_ns


def verify_loop_readback(before, after, portable_id, version, *, slot, start_ms, end_ms, locked=None, name=None):
    """Require both local row IDs and the requested loop to survive in the capture."""
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise SeratoLoopReadbackError("Record the exact Serato DJ Pro version from the application.")
    relative_track = Path(portable_id)
    if (relative_track.is_absolute() or portable_id != relative_track.as_posix()
            or ".." in relative_track.parts or relative_track.suffix.lower() != ".mp3"):
        raise SeratoLoopReadbackError("Use the exact relative MP3 path from the captured asset record.")
    original, restarted = capture_files(before, relative_track), capture_files(after, relative_track)
    inputs = [((mp3_state if role == "mp3" else capture_state), file)
              for folder in (original, restarted) for role, file in folder.items()]
    try:
        states = {file: state(file) for state, file in inputs}
        row_ids = {role: read_row_id(original[role], portable_id) for role in DATABASES}
        for role, row_id in row_ids.items():
            if read_row_id(restarted[role], portable_id) != row_id:
                raise SeratoLoopReadbackError(f"The existing track's record ID changed in {role}.")

        audio = verify_tag_update(original["mp3"], restarted["mp3"], allowed_geob=LOOP_OBJECTS)
        markers = read_markers(original["mp3"])
        expected, expected_legacy = edit_saved_loop(
            *markers, slot=slot, start_ms=start_ms, end_ms=end_ms, locked=locked, name=name,
        )
        if (expected, expected_legacy) == markers:
            raise SeratoLoopReadbackError("The requested edit does not change the saved loop.")
        observed, observed_legacy = read_markers(restarted["mp3"])
        if decode_markers2(expected) != decode_markers2(observed) or expected_legacy != observed_legacy:
            raise SeratoLoopReadbackError("The read-back markers differ from the intended saved-loop edit.")
        hashes = {stage: {role: file_digest(file) for role, file in folder.items()}
                  for stage, folder in (("before", original), ("restarted", restarted))}
        if any(state(file) != states[file] for state, file in inputs):
            raise SeratoLoopReadbackError("A capture changed during verification.")
    except (SQLiteCaptureError, sqlite3.Error, MP3TagCheckError, SeratoLoopProbeError) as error:
        raise SeratoLoopReadbackError(str(error)) from error
    return {
        "reported_serato_version": version,
        "matches_expected": True,
        "track_path_sha256": sha256(portable_id.encode()).hexdigest(),
        "row_ids": row_ids,
        "loop": {"slot": slot, "start_ms": start_ms, "end_ms": end_ms},
        "audio": asdict(audio),
        "input_sha256": hashes,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path, help="Capture before the edit.")
    parser.add_argument("after", type=Path, help="Capture after the restart.")
    parser.add_argument("--portable-id", required=True, help="Exact relative path in the asset record.")
    parser.add_argument("--serato-version", required=True, help="Exact version reported by Serato DJ Pro.")
    parser.add_argument("--slot", type=int, required=True, help="Zero-based saved-loop slot.")
    parser.add_argument("--start-ms", type=int, required=True)
    parser.add_argument("--end-ms", type=int, required=True)
    parser.add_argument("--locked", action=argparse.BooleanOptionalAction)
    parser.add_argument("--name")
    args = parser.parse_args()
    try:
        result = verify_loop_readback(
            args.before, args.after, args.portable_id, args.serato_version, slot=args.slot,
            start_ms=args.start_ms, end_ms=args.end_ms, locked=args.locked, name=args.name,
        )
    except (OSError, SeratoLoopReadbackError) as error:
        parser.exit(1, f"{error}\n")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
