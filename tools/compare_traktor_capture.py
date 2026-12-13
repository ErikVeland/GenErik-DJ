#!/usr/bin/env python3
"""Compare two disposable Traktor Pro 4 NML captures."""

import argparse
from collections import Counter, defaultdict
from copy import deepcopy
from dataclasses import dataclass
from decimal import Decimal, InvalidOperation
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
import re
from stat import S_ISREG
from typing import Optional
from xml.etree import ElementTree as ET


VERSION = "20"
PROGRAM = "Traktor Pro 4"
MAX_BYTES = 16 * 1024 * 1024
MAX_DEPTH = 32
LOCATION_FIELDS = ("VOLUME", "DIR", "FILE")
EDITABLE_ATTRIBUTES = {"TEMPO": ("BPM",), "MUSICAL_KEY": ("VALUE",), "CUE_V2": ("START", "LEN")}
DECIMAL_TEXT = re.compile(r"[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?")
Location = tuple[str, str, str]


class TraktorCaptureError(ValueError):
    """The capture cannot support a reliable comparison."""


@dataclass
class Capture:
    summary: dict
    tracks: dict[Location, ET.Element]
    sections: dict


def file_state(path):
    state = path.stat()
    if not S_ISREG(state.st_mode) or state.st_size > MAX_BYTES:
        raise TraktorCaptureError("Use a regular NML file no larger than 16 MiB.")
    return state.st_dev, state.st_ino, state.st_size, state.st_mtime_ns, state.st_ctime_ns


def read_document(path):
    before = file_state(path)
    with path.open("rb") as file:
        data = file.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES or before != file_state(path) or len(data) != before[2]:
        raise TraktorCaptureError("Use a complete capture that stays unchanged during the read.")
    if b"<!DOCTYPE" in data or b"<!ENTITY" in data:
        raise TraktorCaptureError("Use a capture without document type or entity declarations.")
    encoding = re.match(rb"(?:\xef\xbb\xbf)?<\?xml\s+[^?]*\bencoding\s*=\s*['\"]([^'\"]+)", data)
    if b"\x00" in data or (encoding and encoding[1].lower() not in (b"utf-8", b"utf8")):
        raise TraktorCaptureError("Use a UTF-8 NML capture.")
    try:
        data.decode("utf-8")
        parser = ET.iterparse(BytesIO(data), events=("start", "end"))
        depth = 0
        for event, _ in parser:
            depth += 1 if event == "start" else -1
            if depth > MAX_DEPTH:
                raise TraktorCaptureError("The NML capture exceeds the XML depth limit.")
    except (ET.ParseError, UnicodeError, LookupError) as error:
        raise TraktorCaptureError("Cannot read this UTF-8 NML capture.") from error
    return parser.root, sha256(data).hexdigest()


def significant(text):
    return text if text and text.strip() else ""


def shape(element):
    return (element.tag, element.attrib, significant(element.text),
            tuple(shape(child) for child in element), significant(element.tail))


def fields(element, children, distinguish_grid=False):
    values = {f"@{name}": value for name, value in element.attrib.items()}
    values["#text"] = significant(element.text)
    groups = defaultdict(list)
    for child in children:
        name = child.tag
        if distinguish_grid and name == "CUE_V2" and (child.get("TYPE") == "4" or child.find("GRID") is not None):
            name = "CUE_V2/GRID"
        groups[name].append(shape(child))
    values.update(groups)
    return values


def editable_attributes(entry):
    for child in entry:
        if child.tag == "CUE_V2" and child.get("TYPE") not in {"0", "4", "5"}:
            continue
        for name in EDITABLE_ATTRIBUTES.get(child.tag, ()):
            if name in child.attrib:
                yield child, name
        if child.tag == "CUE_V2" and child.get("TYPE") == "4":
            for grid in child.findall("GRID"):
                if "BPM" in grid.attrib:
                    yield grid, "BPM"


def normalise_editable_numbers(entry):
    for element, name in editable_attributes(entry):
        value = element.attrib[name]
        if not DECIMAL_TEXT.fullmatch(value):
            continue
        try:
            number = Decimal(value)
        except InvalidOperation:
            continue
        if number.is_finite():
            element.attrib[name] = number


def protected_track_shape(entry):
    protected = deepcopy(entry)
    for element, name in editable_attributes(protected):
        if isinstance(element.attrib[name], Decimal):
            element.attrib[name] = None
    return shape(protected)


def read_capture(path, *, normalise_numbers=False):
    root, digest = read_document(path)
    heads, collections = root.findall("HEAD"), root.findall("COLLECTION")
    if (root.tag != "NML" or root.get("VERSION") != VERSION
            or len(heads) != 1 or heads[0].get("PROGRAM") != PROGRAM):
        raise TraktorCaptureError("Use a Traktor Pro 4 NML version 20 capture.")
    if len(collections) != 1:
        raise TraktorCaptureError("The NML capture must contain one collection.")
    collection, = collections
    entries = collection.findall("ENTRY")
    if collection.get("ENTRIES") != str(len(entries)):
        raise TraktorCaptureError("The NML collection entry count differs from the declared count.")

    tracks = {}
    for entry in entries:
        locations = entry.findall("LOCATION")
        if len(locations) != 1 or any(field not in locations[0].attrib for field in LOCATION_FIELDS):
            raise TraktorCaptureError("Each collection entry must have one complete location.")
        location = tuple(locations[0].attrib[field] for field in LOCATION_FIELDS)
        if not location[2] or location in tracks:
            raise TraktorCaptureError("The collection has an empty filename or duplicate location.")
        if normalise_numbers:
            normalise_editable_numbers(entry)
        tracks[location] = entry

    audio_ids = Counter(entry.get("AUDIO_ID") for entry in entries if entry.get("AUDIO_ID"))
    primary_keys = root.findall("./PLAYLISTS//PRIMARYKEY")
    playlist_key_types = Counter(key.get("TYPE") for key in primary_keys)
    location_keys = Counter("".join(location) for location in tracks)
    summary = {
        "sha256": digest,
        "tracks": len(tracks),
        "grid_markers": len(collection.findall("./ENTRY/CUE_V2/GRID")),
        "missing_audio_ids": len(tracks) - sum(audio_ids.values()),
        "duplicate_audio_ids": sum(count > 1 for count in audio_ids.values()),
        "track_playlist_keys": playlist_key_types["TRACK"],
        "stem_playlist_keys": playlist_key_types["STEM"],
        "exact_track_playlist_keys": sum(
            key.get("TYPE") == "TRACK" and location_keys[key.get("KEY")] == 1 for key in primary_keys
        ),
    }
    sections = fields(root, (child for child in root if child.tag != "COLLECTION"))
    collection_metadata = fields(collection, (child for child in collection if child.tag != "ENTRY"))
    collection_metadata.pop("@ENTRIES")
    sections["COLLECTION"] = collection_metadata
    sections["#section_order"] = [child.tag for child in root]
    return Capture(summary, tracks, sections)


def different_fields(before, after):
    return sorted(name for name in before.keys() | after.keys() if before.get(name) != after.get(name))


def location_digest(location):
    return sha256(json.dumps(location, ensure_ascii=False).encode("utf-8")).hexdigest()


def compare_captures(original: Path, edited: Path) -> dict:
    return compare_capture_values(read_capture(original), read_capture(edited))


def compare_capture_values(before: Capture, after: Capture) -> dict:
    common = before.tracks.keys() & after.tracks.keys()
    changes = []
    for location in sorted(common):
        old, new = before.tracks[location], after.tracks[location]
        if shape(old) == shape(new):
            continue
        changed = different_fields(fields(old, old, distinguish_grid=True), fields(new, new, distinguish_grid=True))
        changes.append({"location_sha256": location_digest(location), "fields": changed or ["#structure"]})
    return {
        "nml_version": VERSION,
        "program": PROGRAM,
        "before": before.summary,
        "after": after.summary,
        "added_tracks": sorted(map(location_digest, after.tracks.keys() - before.tracks.keys())),
        "removed_tracks": sorted(map(location_digest, before.tracks.keys() - after.tracks.keys())),
        "changed_tracks": changes,
        "unchanged_tracks": len(common) - len(changes),
        "collection_order_changed": ([key for key in before.tracks if key in common]
                                     != [key for key in after.tracks if key in common]),
        "changed_sections": different_fields(before.sections, after.sections),
    }


def preserves_collection(report):
    return not (report["added_tracks"] or report["removed_tracks"]
                or report["collection_order_changed"] or report["changed_sections"])


def integer_attribute(element, name):
    value = element.get(name, "")
    if not re.fullmatch(r"[+-]?[0-9]+", value):
        return None
    try:
        return int(value)
    except ValueError:
        return None


def verify_cue_change(full_track, reduced_track, index, operation):
    """Verify that the selected cue is the only difference between two entries."""
    marks = full_track.findall("CUE_V2")
    if type(index) is not int or not 0 <= index < len(marks):
        raise TraktorCaptureError("Use a zero-based index from the track's CUE_V2 elements.")
    mark = marks[index]
    kind = {"0": "cue", "5": "loop"}.get(mark.get("TYPE"))
    start = mark.get("START")
    length = mark.get("LEN", Decimal(0))
    slot = integer_attribute(mark, "HOTCUE")
    valid_length = isinstance(length, Decimal) and (length > 0 if kind == "loop" else length == 0)
    if (kind is None or len(mark) or significant(mark.text) or significant(mark.tail)
            or not isinstance(start, Decimal) or start < 0 or not valid_length or slot is None or not -1 <= slot < 8):
        raise TraktorCaptureError("Select a supported cue or saved loop with valid timing and slot.")

    result = {"operation": operation, "index": index, "kind": kind, "hotcue": slot}
    peers = [peer for peer in marks if peer is not mark and integer_attribute(peer, "HOTCUE") == slot]
    if slot == -1:
        order = integer_attribute(mark, "DISPL_ORDER")
        if order is None or order < 0 or any(
            integer_attribute(peer, "TYPE") in {0, 5} and integer_attribute(peer, "DISPL_ORDER") == order
            for peer in peers
        ):
            raise TraktorCaptureError("Select a memory cue or loop with a unique display order.")
        result["display_order"] = order
    elif peers:
        raise TraktorCaptureError("Select a cue or loop with a unique Hot Cue slot.")

    without_mark = deepcopy(full_track)
    without_mark.remove(without_mark.findall("CUE_V2")[index])
    if shape(without_mark) != shape(reduced_track):
        raise TraktorCaptureError("Stage only the selected cue or saved-loop addition or removal.")
    return result


def verify_restart_readback(original: Path, staged: Path, restarted: Path, version: str, *,
                            clear_cue_index: Optional[int] = None, add_cue_index: Optional[int] = None) -> dict:
    """Compare a disposable in-place edit with its post-restart capture."""
    if not re.fullmatch(r"4\.[0-9]+\.[0-9]+", version):
        raise TraktorCaptureError("Record the exact Traktor Pro 4 version from the application.")
    if clear_cue_index is not None and add_cue_index is not None:
        raise TraktorCaptureError("Select either one cue to clear or one cue to add.")
    before = read_capture(original, normalise_numbers=True)
    expected = read_capture(staged, normalise_numbers=True)
    proposal = compare_capture_values(before, expected)
    if not preserves_collection(proposal) or len(proposal["changed_tracks"]) != 1:
        raise TraktorCaptureError("Stage a single existing track edit and preserve the rest of the collection.")
    target = proposal["changed_tracks"][0]["location_sha256"]
    location = next(location for location in before.tracks if location_digest(location) == target)
    track = before.tracks[location]
    updated = expected.tracks[location]
    audio_id = track.get("AUDIO_ID")
    if (not audio_id or audio_id != updated.get("AUDIO_ID")
            or sum(entry.get("AUDIO_ID") == audio_id for entry in before.tracks.values()) != 1):
        raise TraktorCaptureError("Keep the edited track's unique audio identity.")
    cue_change = None
    if clear_cue_index is not None:
        cue_change = verify_cue_change(track, updated, clear_cue_index, "clear")
    elif add_cue_index is not None:
        cue_change = verify_cue_change(updated, track, add_cue_index, "add")
    elif protected_track_shape(track) != protected_track_shape(updated):
        raise TraktorCaptureError("Stage only numeric edits to existing tempo, key, grid or cue fields.")

    observed = read_capture(restarted, normalise_numbers=True)
    readback = compare_capture_values(expected, observed)
    receipt = {
        "reported_traktor_version": version,
        "matches_expected": preserves_collection(readback) and not readback["changed_tracks"],
        "proposal": proposal,
        "readback": readback,
    }
    if cue_change is not None:
        receipt["cue_change"] = cue_change
    return receipt


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path, help="Copy from before the edit.")
    parser.add_argument("after", type=Path, help="Copy from after the edit and restart.")
    parser.add_argument("--expected", type=Path, help="Staged copy containing the intended edit.")
    parser.add_argument("--traktor-version", help="Exact version from the application.")
    cue_change = parser.add_mutually_exclusive_group()
    cue_change.add_argument("--clear-cue-index", type=int, help="Zero-based CUE_V2 index in the original track.")
    cue_change.add_argument("--add-cue-index", type=int, help="Zero-based CUE_V2 index in the staged track.")
    args = parser.parse_args()
    if bool(args.expected) != bool(args.traktor_version):
        parser.error("Use --expected and --traktor-version together.")
    if (args.clear_cue_index is not None or args.add_cue_index is not None) and not args.expected:
        parser.error("Use --expected and --traktor-version for a cue addition or removal.")
    try:
        if args.expected:
            result = verify_restart_readback(args.before, args.expected, args.after, args.traktor_version,
                                             clear_cue_index=args.clear_cue_index, add_cue_index=args.add_cue_index)
        else:
            result = compare_captures(args.before, args.after)
    except (OSError, TraktorCaptureError) as error:
        parser.exit(1, f"{error}\n")
    print(json.dumps(result, indent=2))
    if args.expected and not result["matches_expected"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
