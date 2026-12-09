#!/usr/bin/env python3
"""Compare expected preparation data with a rekordbox XML export."""

import argparse
import difflib
import json
import re
import xml.etree.ElementTree as ET
from decimal import Decimal, InvalidOperation
from pathlib import Path
from urllib.parse import unquote, urlsplit


def file_path(location):
    uri = urlsplit(location)
    if (uri.scheme, uri.netloc.lower()) not in {("file", ""), ("file", "localhost")}:
        raise ValueError(f"Expected a local file URL: {location}")
    if not uri.path.startswith("/") or uri.query or uri.fragment:
        raise ValueError(f"Invalid file URL: {location}")
    if re.search(r"%(?![0-9a-fA-F]{2})", uri.path):
        raise ValueError(f"Invalid escape in file URL: {location}")
    path = unquote(uri.path, errors="strict")
    if "\x00" in path:
        raise ValueError("Invalid file path")
    return path


def number(value):
    parsed = Decimal(value.replace(",", "."))
    if not parsed.is_finite():
        raise ValueError(f"Invalid number: {value}")
    if parsed.is_zero():
        return "0"
    # Strip trailing zeroes without rounding to the active Decimal precision.
    sign, digits, power = parsed.as_tuple()
    while digits[-1] == 0:
        digits = digits[:-1]
        power += 1
    return str(Decimal((sign, digits, power)))


def marker(node):
    attrs = node.attrib
    mark = {
        "type": int(attrs["Type"]),
        "slot": int(attrs["Num"]),
        "name": attrs.get("Name", ""),
        "start": number(attrs["Start"]),
    }
    if mark["type"] == 4:
        mark["end"] = number(attrs["End"])
    return mark


def preparation(track):
    grid = [
        {
            "start": number(node.attrib["Inizio"]),
            "bpm": number(node.attrib["Bpm"]),
            "meter": node.attrib["Metro"],
            "beat": int(node.attrib["Battito"]),
        }
        for node in track.findall("TEMPO")
    ]
    marks = [marker(node) for node in track.findall("POSITION_MARK")]
    return {
        "key": track.get("Tonality", ""),
        "grid": sorted(grid, key=lambda item: Decimal(item["start"])),
        "marks": sorted(marks, key=lambda item: (item["slot"], Decimal(item["start"]), item["type"], item["name"], item.get("end", ""))),
    }


def children(node, tag, count):
    entries = node.findall(tag)
    if int(node.attrib[count]) != len(entries):
        raise ValueError(f"{node.tag} has an incorrect {count}")
    return entries


def playlist_node(node, track_ids, tracks):
    kind = int(node.attrib["Type"])
    result = {"name": node.attrib["Name"]}
    if kind == 0:
        result["children"] = [
            playlist_node(child, track_ids, tracks) for child in children(node, "NODE", "Count")
        ]
    elif kind == 1:
        key_type = int(node.attrib["KeyType"])
        if key_type not in {0, 1}:
            raise ValueError(f"Unknown playlist key type: {key_type}")
        paths = []
        for item in children(node, "TRACK", "Entries"):
            key = item.attrib["Key"]
            path = track_ids[int(key)] if key_type == 0 else file_path(key)
            if path not in tracks:
                raise ValueError(f"Playlist track missing from collection: {path}")
            paths.append(path)
        result["tracks"] = paths
    else:
        raise ValueError(f"Unknown playlist node type: {kind}")
    return result


def snapshot(xml_path):
    source = xml_path.read_text(encoding="utf-8-sig")
    if "<!DOCTYPE" in source or "<!ENTITY" in source:
        raise ValueError("XML declarations for document types and entities are unsupported")
    document = ET.fromstring(source)
    if document.tag != "DJ_PLAYLISTS" or document.get("Version") != "1.0.0":
        raise ValueError("Expected rekordbox XML version 1.0.0")
    collections = document.findall("COLLECTION")
    roots = document.findall("PLAYLISTS/NODE")
    if len(collections) != 1 or len(roots) != 1 or roots[0].get("Type") != "0":
        raise ValueError("Expected one collection and one root playlist folder")
    tracks = {}
    track_ids = {}
    for track in children(collections[0], "TRACK", "Entries"):
        path = file_path(track.attrib["Location"])
        track_id = int(track.attrib["TrackID"])
        if path in tracks or track_id in track_ids:
            raise ValueError(f"Ambiguous collection entry: {path} (ID {track_id})")
        tracks[path] = preparation(track)
        track_ids[track_id] = path
    return {"tracks": tracks, "playlists": playlist_node(roots[0], track_ids, tracks)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("expected", type=Path, help="XML with the expected result")
    parser.add_argument("observed", type=Path, nargs="?", help="XML exported after reopening the collection")
    args = parser.parse_args()
    try:
        expected = json.dumps(snapshot(args.expected), ensure_ascii=False, sort_keys=True, indent=2)
        if not args.observed:
            print(expected)
            return 0
        observed = json.dumps(snapshot(args.observed), ensure_ascii=False, sort_keys=True, indent=2)
    except (OSError, ValueError, KeyError, ET.ParseError, InvalidOperation, RecursionError) as error:
        parser.exit(2, f"Cannot compare rekordbox XML. {error}\n")
    if expected != observed:
        for line in difflib.unified_diff(expected.splitlines(), observed.splitlines(), str(args.expected),
                                         str(args.observed), lineterm=""):
            print(line)
        return 1
    print("Preparation data and playlist tree match.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
