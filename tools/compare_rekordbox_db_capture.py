#!/usr/bin/env python3
"""Compare closed, authorised plaintext rekordbox desktop database captures."""

import argparse
from collections import defaultdict
from contextlib import closing
import json
from pathlib import Path
import re
import sqlite3
from typing import Optional

from rekordbox_roundtrip import HarnessError, file_url, location_key, read_xml_with_digest, snapshot
from sqlite_capture import (
    SQLiteCaptureError as RekordboxCaptureError,
    capture_state,
    compare_rows,
    file_digest,
    open_snapshot,
    quote_identifier,
    schema_digest,
)


TABLES = ("djmdContent", "djmdCue", "contentCue", "djmdPlaylist", "djmdSongPlaylist", "djmdKey")
SQLITE_HEADER = b"SQLite format 3\x00"


def text_keyed_rows(rows):
    for row in rows:
        if type(row[0]) is not str or not row[0]:
            raise RekordboxCaptureError("A native record ID must be non-empty text.")
        yield row


def compare_tables(before, after):
    ordinary = {row[1] for row in before.execute("PRAGMA main.table_list")
                if row[0] == "main" and row[2] == "table"}
    results, unavailable = {}, {}
    for table in TABLES:
        if table not in ordinary:
            unavailable[table] = "No ordinary table with this name."
            continue
        identifier = quote_identifier(table)
        layout = list(before.execute(f"PRAGMA main.table_xinfo({identifier})"))
        columns = [row[1] for row in layout if not row[6]]
        key = [row[1] for row in layout if row[5]]
        if key != ["ID"] or (table == "djmdContent" and not {"UUID", "FolderPath"} <= set(columns)):
            unavailable[table] = "The table lacks the required record identity fields."
            continue
        columns.remove("ID")
        selected = ", ".join(map(quote_identifier, ["ID", *columns]))
        query = f'SELECT {selected} FROM main.{identifier} NOT INDEXED ORDER BY "ID" COLLATE BINARY'
        results[table] = compare_rows(text_keyed_rows(before.execute(query)),
                                      text_keyed_rows(after.execute(query)), columns)
    if "djmdContent" not in results:
        raise RekordboxCaptureError("Use a desktop collection capture with native track ID, UUID and path fields.")
    return results, unavailable


def native_location(path):
    if not isinstance(path, str) or "\x00" in path:
        return None
    if re.match(r"^[A-Za-z]:[/\\]", path):
        path = "/" + path.replace("\\", "/")
    return location_key(file_url(path)) if path.startswith("/") else None


def compare_xml(connection, path):
    root, digest = read_xml_with_digest(path)
    export = snapshot(root)
    product = root.find("PRODUCT")
    by_location = defaultdict(list)
    for native_id, native_path in connection.execute("SELECT ID, FolderPath FROM djmdContent NOT INDEXED"):
        location = native_location(native_path)
        if location is not None:
            by_location[location].append(native_id)
    matches = []
    ambiguous = 0
    for location, track in export["tracks"].items():
        ids = by_location.get(location, ())
        if len(ids) == 1:
            matches.append({"xml_track_id": track["id"], "native_content_id": ids[0]})
        elif ids:
            ambiguous += 1
    matches.sort(key=lambda match: (match["xml_track_id"] or "", match["native_content_id"]))
    return {
        "sha256": digest,
        "product": {key: product.get(key) for key in ("Name", "Version")} if product is not None else None,
        "xml_tracks": len(export["tracks"]),
        "matches": matches,
        "matching_ids": sum(match["xml_track_id"] == match["native_content_id"] for match in matches),
        "ambiguous_xml_tracks": ambiguous,
        "unmatched_xml_tracks": len(export["tracks"]) - len(matches) - ambiguous,
    }


def compare_captures(original: Path, edited: Path, *, before_xml: Optional[Path] = None,
                     after_xml: Optional[Path] = None) -> dict:
    if sqlite3.sqlite_version_info < (3, 37, 0):
        raise RekordboxCaptureError("Use SQLite 3.37 or later to identify ordinary tables.")
    original, edited = original.resolve(), edited.resolve()
    states = {path: capture_state(path) for path in (original, edited)}
    for path in states:
        with path.open("rb") as file:
            if file.read(len(SQLITE_HEADER)) != SQLITE_HEADER:
                raise RekordboxCaptureError("Use an authorised plaintext SQLite capture.")
    digests = {path: file_digest(path) for path in states}
    try:
        with closing(open_snapshot(original)) as before, closing(open_snapshot(edited)) as after:
            before_version, = before.execute("PRAGMA main.user_version").fetchone()
            after_version, = after.execute("PRAGMA main.user_version").fetchone()
            signature = schema_digest(before)
            if before_version != after_version or signature != schema_digest(after):
                raise RekordboxCaptureError("The native database schemas differ.")
            tables, unavailable = compare_tables(before, after)
            xml = {}
            if before_xml is not None:
                xml["before_xml"] = compare_xml(before, before_xml)
            if after_xml is not None:
                xml["after_xml"] = compare_xml(after, after_xml)
    except (sqlite3.Error, HarnessError) as error:
        raise RekordboxCaptureError(f"Cannot compare the captures. {error}") from error
    if any(capture_state(path) != state for path, state in states.items()):
        raise RekordboxCaptureError("A native capture changed during the comparison.")
    return {
        "user_version": before_version,
        "schema_sha256": signature,
        "before_sha256": digests[original],
        "after_sha256": digests[edited],
        "tables": tables,
        "unavailable_tables": unavailable,
        "tracks_with_changed_uuid": [row["id"] for row in tables["djmdContent"]["changed"] if "UUID" in row["columns"]],
        **xml,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path, help="Closed native capture from before the edit.")
    parser.add_argument("after", type=Path, help="Closed native capture from after the edit and restart.")
    parser.add_argument("--before-xml", type=Path, help="Collection XML from the first capture.")
    parser.add_argument("--after-xml", type=Path, help="Collection XML from the second capture.")
    args = parser.parse_args()
    try:
        result = compare_captures(args.before, args.after, before_xml=args.before_xml, after_xml=args.after_xml)
    except (OSError, RekordboxCaptureError) as error:
        parser.exit(1, f"{error}\n")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
