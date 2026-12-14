#!/usr/bin/env python3
"""Compare closed, authorised plaintext rekordbox desktop database captures."""

import argparse
from collections import Counter, defaultdict
from contextlib import closing
from dataclasses import dataclass
import json
from pathlib import Path
import re
import sqlite3
from typing import Optional

from rekordbox_analysis import capture_grid, compare_grid_pair, compare_grids
from rekordbox_playlists import active_rows, columns, compare_playlists, pair_export_playlists, read_playlists
from rekordbox_roundtrip import (
    HarnessError, close_number, compare_documents, file_url, location_key, read_xml_with_digest, snapshot,
)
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
# Native Kind skips 4 between pads C and D.
HOTCUE_SLOTS = {kind: slot for slot, kind in enumerate((1, 2, 3, *range(5, 18)))}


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


@dataclass
class AnalysisTrack:
    uuid: str
    media: Optional[str]
    path: Optional[str]


def analysis_tracks(connection):
    columns = {row[1] for row in connection.execute("PRAGMA main.table_info(djmdContent)")}
    if "AnalysisDataPath" not in columns:
        raise RekordboxCaptureError("The native collection lacks an analysis path field.")
    rows = connection.execute("SELECT ID, UUID, FolderPath, AnalysisDataPath FROM djmdContent NOT INDEXED")
    return {key: AnalysisTrack(uuid, native_location(path), analysis)
            for key, uuid, path, analysis in text_keyed_rows(rows)}


def compare_analysis(before, after, before_root, after_root):
    roots = (before_root.expanduser().resolve(), after_root.expanduser().resolve())
    if not all(root.is_dir() for root in roots):
        raise RekordboxCaptureError("Use two capture directories that contain the PIONEER folder.")
    first, second = analysis_tracks(before), analysis_tracks(after)
    collections = (first, second)
    uuids = [Counter(track.uuid for track in tracks.values()) for tracks in collections]
    media = [Counter(track.media for track in tracks.values()) for tracks in collections]
    results = []
    for key in sorted(first.keys() & second.keys()):
        left, right = first[key], second[key]
        same_uuid = (isinstance(left.uuid, str) and left.uuid and left.uuid == right.uuid
                     and all(counts[left.uuid] == 1 for counts in uuids))
        same_media = (left.media and left.media == right.media and all(counts[left.media] == 1 for counts in media))
        if not (same_uuid and same_media):
            issue = "Native UUID is missing, changed or ambiguous." if not same_uuid else "Native media path is missing, changed or ambiguous."
            unverified = {"status": "unverified", "issue": issue}
            results.append({"id": key, "identity": "unverified", "issue": issue, "primary": {"status": "unverified"},
                            "extended": {"status": "unverified"}, "grid_pair": {"before": unverified, "after": unverified}})
            continue
        primary = [capture_grid(root, track.path, track.media, native_location) for root, track in zip(roots, (left, right))]
        extended = [capture_grid(root, track.path, track.media, native_location, extended=True)
                    for root, track in zip(roots, (left, right))]
        results.append({
            "id": key,
            "identity": "same",
            "primary": compare_grids(*primary),
            "extended": compare_grids(*extended),
            "grid_pair": {phase: compare_grid_pair(pqtz, pqt2)
                          for phase, pqtz, pqt2 in zip(("before", "after"), primary, extended)},
        })
    return {"tracks": results, "added": sorted(second.keys() - first.keys()), "removed": sorted(first.keys() - second.keys())}


def native_tracks(connection):
    rows = connection.execute("SELECT ID, UUID, FolderPath FROM djmdContent NOT INDEXED")
    return {key: (uuid, path) for key, uuid, path in text_keyed_rows(rows)}


def compare_xml(tracks, document, playlists):
    root, digest = document
    export = snapshot(root)
    product = root.find("PRODUCT")
    by_location = defaultdict(list)
    for native_id, (_, native_path) in tracks.items():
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
    unique_locations = {location: ids[0] for location, ids in by_location.items() if len(ids) == 1}
    playlist_matches, identities = pair_export_playlists(
        playlists, export["playlists"], export["folders"], unique_locations, digest)
    report = {
        "sha256": digest,
        "product": {key: product.get(key) for key in ("Name", "Version")} if product is not None else None,
        "xml_tracks": len(export["tracks"]),
        "matches": matches,
        "matching_ids": sum(match["xml_track_id"] == match["native_content_id"] for match in matches),
        "ambiguous_xml_tracks": ambiguous,
        "unmatched_xml_tracks": len(export["tracks"]) - len(matches) - ambiguous,
        "playlists": playlist_matches,
    }
    if identities is not None:
        report["playlist_identities"] = identities
    return report


def export_links_match(before, after, before_tracks, after_tracks):
    def links(report):
        return {match["xml_track_id"]: match["native_content_id"] for match in report["matches"]}

    original, restarted = links(before), links(after)
    if (not original or None in original or original != restarted
            or len(original) != before["xml_tracks"] or len(restarted) != after["xml_tracks"]):
        return False
    old_uuids = Counter(uuid for uuid, _ in before_tracks.values())
    new_uuids = Counter(uuid for uuid, _ in after_tracks.values())
    for key in original.values():
        uuid, _ = before_tracks[key]
        if not (isinstance(uuid, str) and uuid.strip() and uuid == after_tracks[key][0]
                and old_uuids[uuid] == new_uuids[uuid] == 1):
            return False
    return True


def exported_native_bpms(connection, export):
    columns = {row[1] for row in connection.execute("PRAGMA main.table_info(djmdContent)")}
    if "BPM" not in columns:
        return {}
    bpms = dict(connection.execute("SELECT ID, BPM FROM djmdContent NOT INDEXED"))
    return {match["xml_track_id"]: bpms.get(match["native_content_id"]) for match in export["matches"]}


def average_bpm_changed_to(first, second, original, expected):
    return (type(first) is int and type(second) is int and first != second
            and close_number(first / 100, original, 0.01) and close_number(second / 100, expected, 0.01))


def hotcue_positions(track):
    return {mark["slot"]: (mark["start"], mark["end"]) for mark in track["marks"]
            if 0 <= mark["slot"] < len(HOTCUE_SLOTS)}


def exported_native_hotcues(connection, export):
    if not any(row[:3] == ("main", "djmdCue", "table") for row in connection.execute("PRAGMA main.table_list")):
        return None
    layout = columns(connection, "djmdCue")
    if not {"ContentID", "Kind", "InMsec", "OutMsec"} <= layout:
        return None
    tracks = {match["native_content_id"]: match["xml_track_id"] for match in export["matches"]}
    positions = defaultdict(list)
    for content, kind, start, end in active_rows(connection, "djmdCue", "ContentID, Kind, InMsec, OutMsec", layout):
        if content in tracks and type(kind) is int and kind in HOTCUE_SLOTS:
            positions[(tracks[content], HOTCUE_SLOTS[kind])].append((start, end))
    return positions


def hotcue_position_matches(rows, expected):
    if expected is None:
        return len(rows) == 0
    if len(rows) != 1:
        return False
    (start, end), = rows
    if type(start) is not int or type(end) is not int or start < 0:
        return False
    expected_start, expected_end = expected
    if not close_number(start / 1000, expected_start, 0.001):
        return False
    if expected_end is None:
        return end == -1
    return end > start and close_number(end / 1000, expected_end, 0.001)


def verify_restart_readback(expected_xml, original, restarted, before_tracks, after_tracks, linked, connections):
    expected, expected_digest = read_xml_with_digest(expected_xml)
    before, after = linked["before_xml"], linked["after_xml"]
    original_product, restarted_product = before["product"] or {}, after["product"] or {}
    version = original_product.get("Version") or ""
    same_version = (re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+(?:\.[0-9]+)?", version) is not None
                    and version == restarted_product.get("Version")
                    and all((product.get("Name") or "").casefold() == "rekordbox"
                            for product in (original_product, restarted_product)))
    structural = {"structure", "identity"}
    proposal = compare_documents(expected, original, original)
    proposal_failures = {check["category"] for check in proposal["checks"] if check["status"] != "pass"}
    readback = compare_documents(expected, restarted, original)
    checks = {
        "same_reported_version": same_version,
        "expected_xml_has_edit": bool(proposal_failures) and not (proposal_failures & structural),
        "export_matches_expected": readback["status"] == "pass",
        "native_inventory_stable": before_tracks == after_tracks,
        "export_links_stable": export_links_match(before, after, before_tracks, after_tracks),
    }
    bpm_changes, hotcue_changes = {}, {}
    if checks["expected_xml_has_edit"]:
        old_values, new_values = snapshot(original)["tracks"], snapshot(expected)["tracks"]
        for path, old in old_values.items():
            first, second = old["average_bpm"], new_values[path]["average_bpm"]
            if not close_number(first, second, 0.01):
                bpm_changes[old["id"]] = (first, second)
            old_cues, new_cues = hotcue_positions(old), hotcue_positions(new_values[path])
            for slot in old_cues.keys() | new_cues.keys():
                first, second = old_cues.get(slot), new_cues.get(slot)
                if first != second:
                    hotcue_changes[(old["id"], slot)] = (first, second)
    if bpm_changes:
        first, second = (exported_native_bpms(connection, export)
                         for connection, export in zip(connections, (before, after)))
        checks["native_bpm_matches_expected"] = all(
            average_bpm_changed_to(first.get(key), second.get(key), old, new)
            for key, (old, new) in bpm_changes.items()
        )
    if hotcue_changes:
        first, second = (exported_native_hotcues(connection, export)
                         for connection, export in zip(connections, (before, after)))
        checks["native_hotcue_positions_match_expected"] = first is not None and second is not None and all(
            first.get(key, []) != second.get(key, [])
            and hotcue_position_matches(first.get(key, []), old)
            and hotcue_position_matches(second.get(key, []), new)
            for key, (old, new) in hotcue_changes.items()
        )
    return {
        "status": "pass" if all(checks.values()) else "fail",
        "reported_rekordbox_version": version if same_version else None,
        "expected_xml_sha256": expected_digest,
        "exported_tracks": after["xml_tracks"],
        "native_bpm_tracks": len(bpm_changes),
        "native_hotcue_slots": len(hotcue_changes),
        "checks": checks,
        "failed_export_checks": dict(Counter(check["category"] for check in readback["checks"]
                                             if check["status"] != "pass")),
        "scope": "Expected export values, native track identity, requested average BPM and Hot Cue A–P position changes.",
    }


def compare_captures(original: Path, edited: Path, *, before_xml: Optional[Path] = None,
                     after_xml: Optional[Path] = None, before_analysis: Optional[Path] = None,
                     after_analysis: Optional[Path] = None, expected_xml: Optional[Path] = None) -> dict:
    if sqlite3.sqlite_version_info < (3, 37, 0):
        raise RekordboxCaptureError("Use SQLite 3.37 or later to identify ordinary tables.")
    if (before_analysis is None) != (after_analysis is None):
        raise RekordboxCaptureError("Supply both analysis capture directories.")
    if expected_xml is not None and (before_xml is None or after_xml is None):
        raise RekordboxCaptureError("Supply both vendor exports with the expected XML.")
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
            old_lists = new_lists = None
            if {"djmdPlaylist", "djmdSongPlaylist"} <= tables.keys():
                old_lists, new_lists = read_playlists(before), read_playlists(after)
            native_playlists = compare_playlists(old_lists, new_lists)
            linked = {}
            if before_xml is not None:
                before_document, before_tracks = read_xml_with_digest(before_xml), native_tracks(before)
                linked["before_xml"] = compare_xml(before_tracks, before_document, old_lists)
            if after_xml is not None:
                after_document, after_tracks = read_xml_with_digest(after_xml), native_tracks(after)
                linked["after_xml"] = compare_xml(after_tracks, after_document, new_lists)
            if expected_xml is not None:
                linked["restart_readback"] = verify_restart_readback(
                    expected_xml, before_document[0], after_document[0], before_tracks, after_tracks, linked, (before, after))
            if before_analysis is not None:
                linked["analysis_grids"] = compare_analysis(before, after, before_analysis, after_analysis)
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
        "native_playlists": native_playlists,
        "tracks_with_changed_uuid": [row["id"] for row in tables["djmdContent"]["changed"] if "UUID" in row["columns"]],
        **linked,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path, help="Closed native capture from before the edit.")
    parser.add_argument("after", type=Path, help="Closed native capture from after the edit and restart.")
    parser.add_argument("--before-xml", type=Path, help="Collection XML from the first capture.")
    parser.add_argument("--after-xml", type=Path, help="Collection XML from the second capture.")
    parser.add_argument("--expected-xml", type=Path, help="XML with the intended collection values.")
    parser.add_argument("--before-analysis", type=Path, help="Folder that contains PIONEER from the first capture.")
    parser.add_argument("--after-analysis", type=Path, help="Folder that contains PIONEER from the second capture.")
    args = parser.parse_args()
    try:
        result = compare_captures(args.before, args.after, before_xml=args.before_xml, after_xml=args.after_xml,
                                  before_analysis=args.before_analysis, after_analysis=args.after_analysis,
                                  expected_xml=args.expected_xml)
    except (OSError, RekordboxCaptureError) as error:
        parser.exit(1, f"{error}\n")
    print(json.dumps(result, indent=2))
    if result.get("restart_readback", {}).get("status") == "fail":
        raise SystemExit(1)


if __name__ == "__main__":
    main()
