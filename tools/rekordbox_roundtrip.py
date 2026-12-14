import argparse
import copy
import hashlib
import json
import math
import os
from pathlib import Path
import posixpath
import re
import struct
import sys
import tempfile
import unicodedata
from urllib.parse import quote, unquote, urlsplit
import uuid
import wave
import xml.etree.ElementTree as ET


FIXTURE_COMMIT = "9e638090e5bbc4541be5a77579aa2e1d07191e44"
FIXTURE = Path(__file__).resolve().parents[1] / "docs/coordination/fixtures/rekordbox-roundtrip.xml"
MARKER = ".generik-rekordbox-sandbox.json"
SCHEMA = 1
SAMPLE_RATE = 44100
DURATION = 32
MAX_XML_BYTES = 4 * 1024 * 1024
METADATA = ("Name", "Artist", "Album", "Comments", "Tonality", "Rating")
CASES = {
    "original": "Original fixture, with only disposable media locations changed.",
    "seed": "Extended baseline: all four cue/loop kinds, two memory cues, metadata and nested playlists.",
    "grid-edit": "Track 101: 0.375 s / 124 BPM / beat 2, then 16.625 s / 130 BPM / beat 3; average 124 BPM.",
    "cue-loop-edit": "Track 101: Hot Cue A 2.625 s; first memory cue 5.625 s; memory loop 8.625–11.125 s; hot loop B 12.625–15.125 s. Edited names are in XML.",
    "clear-hot-cue": "Remove only track 101 Hot Cue A. Keep its hot loop and all memory marks.",
    "clear-memory-cue": "Remove only track 101 memory cue at 4.125 s. Keep the memory cue at 6.125 s and all loops.",
    "clear-memory-loop": "Remove only track 101 memory loop. Keep both memory cues and hot marks.",
    "clear-hot-loop": "Remove only track 101 hot loop B. Keep Hot Cue A and all memory marks.",
    "clear-all-marks": "Remove all track 101 position marks. Track 202 remains the control.",
    "clear-grid": "Remove all track 101 TEMPO elements. Keep AverageBpm and track 202 unchanged.",
    "playlist-order": "Change Two-way round trip from [202, 101] to [101, 202]. Keep the nested control playlist.",
    "playlist-clear": "Empty Two-way round trip. Keep the playlist, its folder and the nested control playlist.",
    "rekeyed": "Use source IDs 1001/2002 for the same two paths; rewrite all playlist references.",
    "location-keys": "Use Location references (KeyType=1) for both playlists.",
    "combined-edit": "Combine grid, cue/loop and playlist order edits on track 101; change its key to Dm.",
    "rekordbox-edit": "Oracle only: edit track 202 in rekordbox to 0.500 s / 130 BPM / beat 2, Hot Cue A 3.250 s, memory loop 16.500–19.500 s and key Gm. Reverse Two-way round trip.",
}


class HarnessError(ValueError):
    pass


def sha256(path):
    digest = hashlib.sha256()
    with Path(path).open("rb") as handle:
        for chunk in iter(lambda: handle.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest()


def require(condition, message):
    if not condition:
        raise HarnessError(message)


def plain_path(path):
    path = Path(os.path.abspath(os.path.expanduser(str(path))))
    for part in (path, *path.parents):
        require(not part.is_symlink(), "Refuse a symbolic link: " + str(part))
    return path


def contained_path(root, value):
    path = Path(value)
    if not path.is_absolute():
        path = root / path
    path = plain_path(path)
    require(path != root and root in path.parents, "Path is outside the sandbox: " + str(path))
    return path


def write_new(path, content):
    with Path(path).open("x", encoding="utf-8", newline="\n") as handle:
        handle.write(content)


def json_text(value):
    return json.dumps(value, indent=4, ensure_ascii=False, allow_nan=False) + "\n"


def xml_text(root):
    root = copy.deepcopy(root)
    ET.indent(root, space="    ")
    return '<?xml version="1.0" encoding="UTF-8"?>\n' + ET.tostring(root, encoding="unicode") + "\n"


def read_xml_with_digest(path):
    path = Path(path)
    with path.open("rb") as handle:
        data = handle.read(MAX_XML_BYTES + 1)
    require(len(data) <= MAX_XML_BYTES, "XML exceeds the 4 MiB fixture limit.")
    try:
        text = data.decode("utf-8-sig")
    except UnicodeError as error:
        raise HarnessError("XML must use UTF-8.") from error
    require(not re.search(r"<!\s*(DOCTYPE|ENTITY)\b", text, re.IGNORECASE), "DTD and entity declarations are not accepted.")
    try:
        root = ET.fromstring(text)
    except ET.ParseError as error:
        raise HarnessError("Invalid XML: " + str(error)) from error
    require(root.tag == "DJ_PLAYLISTS", "Expected a DJ_PLAYLISTS document.")
    return root, hashlib.sha256(data).hexdigest()


def read_xml(path):
    return read_xml_with_digest(path)[0]


def location_key(value):
    require(isinstance(value, str) and bool(value), "Track Location is missing.")
    try:
        parts = urlsplit(value)
        require(parts.scheme.lower() == "file", "Only local file URLs are accepted.")
        require(parts.netloc.lower() in ("", "localhost"), "Remote file URL is not accepted.")
        require(not parts.query and not parts.fragment, "Escape query and fragment characters in media paths.")
        require(not re.search(r"%(?![0-9a-fA-F]{2})", parts.path), "Invalid percent escape in media path.")
        decoded = unquote(parts.path, encoding="utf-8", errors="strict")
    except (ValueError, UnicodeError) as error:
        raise HarnessError("Invalid local media URL: " + value) from error
    require(decoded.startswith("/") and "\x00" not in decoded, "Media path must be absolute and contain no NUL.")
    return unicodedata.normalize("NFC", posixpath.normpath(decoded))


def file_url(path):
    return "file://localhost" + quote(str(path), safe="/")


def number(element, name, default=None):
    value = element.get(name)
    if value is None:
        require(default is not None, element.tag + " is missing " + name)
        return default
    try:
        result = float(value)
    except ValueError as error:
        raise HarnessError("Invalid number for " + name + ": " + value) from error
    require(math.isfinite(result) and result >= 0, "Invalid nonnegative finite number for " + name)
    return result


def integer(value, name):
    require(value is not None and re.fullmatch(r"-?\d+", value) is not None, "Invalid integer for " + name)
    return int(value)


def count(element, attribute, children):
    require(integer(element.get(attribute), attribute) == len(children), "Incorrect " + element.tag + " " + attribute + " count.")


def snapshot(root):
    collections = root.findall("COLLECTION")
    playlist_roots = root.findall("PLAYLISTS")
    require(len(collections) == len(playlist_roots) == 1, "Expected one COLLECTION and one PLAYLISTS element.")
    collection = collections[0]
    elements = collection.findall("TRACK")
    count(collection, "Entries", elements)
    tracks = {}
    by_id = {}
    for element in elements:
        location = location_key(element.get("Location"))
        require(location not in tracks, "Duplicate media location: " + location)
        track_id = element.get("TrackID")
        if track_id is not None:
            track_id = str(integer(track_id, "TrackID"))
            require(track_id not in by_id, "Duplicate TrackID: " + track_id)
            by_id[track_id] = location
        grids = []
        starts = set()
        for tempo in element.findall("TEMPO"):
            start = number(tempo, "Inizio")
            bpm = number(tempo, "Bpm")
            require(bpm > 0, "Grid BPM must be greater than zero.")
            require(start not in starts, "Duplicate grid start: " + str(start))
            starts.add(start)
            meter = tempo.get("Metro", "")
            require(re.fullmatch(r"[1-9]\d*/[1-9]\d*", meter) is not None, "Invalid grid meter.")
            beat = integer(tempo.get("Battito"), "Battito")
            require(1 <= beat <= int(meter.split("/")[0]), "Grid beat is outside its meter.")
            grids.append({"start": start, "bpm": bpm, "meter": meter, "beat": beat})
        marks = []
        slots = set()
        for mark in element.findall("POSITION_MARK"):
            kind = integer(mark.get("Type"), "Type")
            slot = integer(mark.get("Num"), "Num")
            require(kind in range(5) and slot >= -1, "Unsupported position mark type or slot.")
            start = number(mark, "Start")
            end = number(mark, "End") if kind == 4 else None
            if end is not None:
                require(end > start, "Loop end must be after loop start.")
            if slot >= 0:
                require(slot not in slots, "Duplicate Hot Cue slot: " + str(slot))
                slots.add(slot)
            marks.append({"type": kind, "slot": slot, "name": mark.get("Name", ""), "start": start, "end": end})
        metadata = {key: element.get(key, "") for key in METADATA}
        metadata["Rating"] = str(integer(element.get("Rating", "0"), "Rating"))
        tracks[location] = {
            "id": track_id,
            "metadata": metadata,
            "average_bpm": number(element, "AverageBpm", 0.0),
            "grids": sorted(grids, key=lambda grid: grid["start"]),
            "marks": marks,
        }
    playlists = {}
    folders = set()

    def visit(node, parent):
        name = node.get("Name")
        require(name is not None and bool(name), "Playlist node has no name.")
        path = parent + (name,)
        kind = node.get("Type")
        if kind == "0":
            folders.add(path)
            children = node.findall("NODE")
            count(node, "Count", children)
            require(not node.findall("TRACK"), "Folder contains track references.")
            names = [child.get("Name") for child in children]
            require(len(names) == len(set(names)), "Duplicate sibling playlist/folder name: " + "/".join(path))
            for child in children:
                visit(child, path)
        elif kind == "1":
            require(not node.findall("NODE"), "Playlist contains nested nodes.")
            children = node.findall("TRACK")
            count(node, "Entries", children)
            key_type = node.get("KeyType")
            require(key_type in ("0", "1"), "Unsupported playlist KeyType.")
            members = []
            for child in children:
                key = child.get("Key")
                if key_type == "0":
                    key = str(integer(key, "playlist Key"))
                    require(key in by_id, "Dangling playlist TrackID: " + key)
                    members.append(by_id[key])
                else:
                    key = location_key(key)
                    require(key in tracks, "Dangling playlist Location: " + key)
                    members.append(key)
            playlists[path] = members
        else:
            raise HarnessError("Unsupported playlist node Type.")

    nodes = playlist_roots[0].findall("NODE")
    require(len(nodes) == 1 and nodes[0].get("Type") == "0" and nodes[0].get("Name") == "ROOT", "Expected one ROOT folder.")
    visit(nodes[0], ())
    return {"tracks": tracks, "playlists": playlists, "folders": folders}


def close_number(left, right, tolerance):
    return abs(left - right) <= tolerance + 1e-12


def matching_marks(expected, actual, tolerance):
    def same(left, right):
        if any(left[key] != right[key] for key in ("type", "slot", "name")):
            return False
        if not close_number(left["start"], right["start"], tolerance):
            return False
        if left["end"] is None or right["end"] is None:
            return left["end"] is right["end"]
        return close_number(left["end"], right["end"], tolerance)

    assigned = {}

    def assign(index, visited):
        for candidate, mark in enumerate(actual):
            if candidate in visited or not same(expected[index], mark):
                continue
            visited.add(candidate)
            if candidate not in assigned or assign(assigned[candidate], visited):
                assigned[candidate] = index
                return True
        return False

    return len(expected) == len(actual) and all(assign(index, set()) for index in range(len(expected)))


def compare_documents(expected_root, actual_root, before_root, time_tolerance=0.001, bpm_tolerance=0.01):
    require(math.isfinite(time_tolerance) and 0 <= time_tolerance <= 0.010, "Time tolerance must be between 0 and 10 ms.")
    require(math.isfinite(bpm_tolerance) and 0 <= bpm_tolerance <= 0.1, "BPM tolerance must be between 0 and 0.1.")
    checks = []

    def check(category, subject, passed, expected=None, actual=None):
        entry = {"category": category, "subject": subject, "status": "pass" if passed else "fail"}
        if not passed:
            entry.update({"expected": expected, "actual": actual})
        checks.append(entry)

    parsed = {}
    for name, document in (("expected", expected_root), ("actual", actual_root), ("before", before_root)):
        try:
            parsed[name] = snapshot(document)
            check("structure", name, True)
        except HarnessError as error:
            check("structure", name, False, "Valid fixture XML with unique identities", str(error))
    if len(parsed) == 3:
        expected = parsed["expected"]
        actual = parsed["actual"]
        before = parsed["before"]
        locations = set(expected["tracks"])
        for label, document in (("actual", actual), ("before", before)):
            check("identity", label + " media inventory", locations == set(document["tracks"]), sorted(locations), sorted(document["tracks"]))
        for location in sorted(locations & set(actual["tracks"]) & set(before["tracks"])):
            wanted = expected["tracks"][location]
            observed = actual["tracks"][location]
            previous_id = before["tracks"][location]["id"]
            check("identity", location + " native TrackID", previous_id is not None and observed["id"] == previous_id, previous_id, observed["id"])
            for key in METADATA:
                check("metadata", location + " " + key, wanted["metadata"][key] == observed["metadata"][key], wanted["metadata"][key], observed["metadata"][key])
            check("grids", location + " AverageBpm", close_number(wanted["average_bpm"], observed["average_bpm"], bpm_tolerance), wanted["average_bpm"], observed["average_bpm"])
            left = wanted["grids"]
            right = observed["grids"]
            equal = len(left) == len(right) and all(
                first["meter"] == second["meter"]
                and first["beat"] == second["beat"]
                and close_number(first["start"], second["start"], time_tolerance)
                and close_number(first["bpm"], second["bpm"], bpm_tolerance)
                for first, second in zip(left, right)
            )
            check("grids", location + " all TEMPO segments", equal, left, right)
            groups = (
                ("hot_cues", lambda mark: mark["type"] == 0 and mark["slot"] >= 0),
                ("memory_cues", lambda mark: mark["type"] == 0 and mark["slot"] == -1),
                ("hot_loops", lambda mark: mark["type"] == 4 and mark["slot"] >= 0),
                ("memory_loops", lambda mark: mark["type"] == 4 and mark["slot"] == -1),
                ("other_marks", lambda mark: mark["type"] in (1, 2, 3)),
            )
            for category, predicate in groups:
                left = [mark for mark in wanted["marks"] if predicate(mark)]
                right = [mark for mark in observed["marks"] if predicate(mark)]
                check(category, location, matching_marks(left, right, time_tolerance), left, right)
        check("playlists", "folder paths", expected["folders"] == actual["folders"], sorted(expected["folders"]), sorted(actual["folders"]))
        check("playlists", "playlist paths", set(expected["playlists"]) == set(actual["playlists"]), sorted(expected["playlists"]), sorted(actual["playlists"]))
        for path in sorted(set(expected["playlists"]) & set(actual["playlists"])):
            left = expected["playlists"][path]
            right = actual["playlists"][path]
            check("playlists", "/".join(path) + " ordered members", left == right, left, right)
    return {
        "schema_version": SCHEMA,
        "evidence": "XML comparison only; application execution and restart are not established by this tool.",
        "automatic_sync": "not_tested",
        "tolerances": {"seconds": time_tolerance, "bpm": bpm_tolerance},
        "status": "fail" if any(item["status"] == "fail" for item in checks) else "pass",
        "checks": checks,
    }


def update_counts(root):
    root.find("COLLECTION").set("Entries", str(len(root.findall("COLLECTION/TRACK"))))
    for node in root.findall(".//NODE"):
        if node.get("Type") == "0":
            node.set("Count", str(len(node.findall("NODE"))))
        else:
            node.set("Entries", str(len(node.findall("TRACK"))))


def track(root, identifier):
    return root.find("./COLLECTION/TRACK[@TrackID='" + identifier + "']")


def playlist(root):
    return root.find(".//NODE[@Name='Two-way round trip']")


def set_order(root, identifiers):
    node = playlist(root)
    for child in list(node):
        node.remove(child)
    for identifier in identifiers:
        ET.SubElement(node, "TRACK", {"Key": identifier})
    update_counts(root)


def grid_edit(root):
    first = track(root, "101")
    first.set("AverageBpm", "124.00")
    for tempo, values in zip(first.findall("TEMPO"), (("0.375", "124.00", "2"), ("16.625", "130.00", "3"))):
        tempo.set("Inizio", values[0])
        tempo.set("Bpm", values[1])
        tempo.set("Battito", values[2])


def cue_loop_edit(root):
    first = track(root, "101")
    for mark in first.findall("POSITION_MARK"):
        name = mark.get("Name")
        edits = {
            "Hot Cue A": ("Hot Cue A edited", "2.625", None),
            "Memory cue & test": ("Memory cue edited", "5.625", None),
            "Memory loop": ("Memory loop edited", "8.625", "11.125"),
            "Hot loop B": ("Hot loop B edited", "12.625", "15.125"),
        }
        if name in edits:
            new_name, start, end = edits[name]
            mark.set("Name", new_name)
            mark.set("Start", start)
            if end is not None:
                mark.set("End", end)


def make_variants(original, audio_paths):
    original = copy.deepcopy(original)
    require([item.get("TrackID") for item in original.findall("COLLECTION/TRACK")] == ["101", "202"], "The source fixture identities have changed.")
    for element, path in zip(original.findall("COLLECTION/TRACK"), audio_paths):
        element.set("Location", file_url(path))
    seed = copy.deepcopy(original)
    for element in seed.findall("COLLECTION/TRACK"):
        element.set("Album", "Disposable sync fixture")
        element.set("Comments", "Keep metadata & media in place")
        element.set("Rating", "153")
        element.set("TotalTime", str(DURATION))
        element.set("SampleRate", str(SAMPLE_RATE))
        element.set("Kind", "WAV File")
    first = track(seed, "101")
    ET.SubElement(first, "POSITION_MARK", {"Name": "Memory cue & test", "Type": "0", "Start": "4.125", "Num": "-1"})
    ET.SubElement(first, "POSITION_MARK", {"Name": "Memory cue retained", "Type": "0", "Start": "6.125", "Num": "-1"})
    ET.SubElement(first, "POSITION_MARK", {"Name": "Hot loop B", "Type": "4", "Start": "12.125", "End": "14.125", "Num": "1"})
    second = track(seed, "202")
    second.set("Tonality", "F#m")
    ET.SubElement(second, "POSITION_MARK", {"Name": "Control Hot Cue A", "Type": "0", "Start": "2.250", "Num": "0"})
    ET.SubElement(second, "POSITION_MARK", {"Name": "Control memory loop", "Type": "4", "Start": "16.250", "End": "18.250", "Num": "-1"})
    folder = seed.find(".//NODE[@Name='Sync Fixtures']")
    nested = ET.SubElement(folder, "NODE", {"Type": "0", "Name": "Keep & Check", "Count": "1"})
    control = ET.SubElement(nested, "NODE", {"Type": "1", "Name": "Control order", "KeyType": "0", "Entries": "2"})
    ET.SubElement(control, "TRACK", {"Key": "101"})
    ET.SubElement(control, "TRACK", {"Key": "202"})
    update_counts(seed)
    variants = {"original": original, "seed": seed}
    for name in CASES:
        if name in variants:
            continue
        variant = copy.deepcopy(seed)
        first = track(variant, "101")
        if name in ("grid-edit", "combined-edit"):
            grid_edit(variant)
        if name in ("cue-loop-edit", "combined-edit"):
            cue_loop_edit(variant)
        clear_names = {
            "clear-hot-cue": "Hot Cue A",
            "clear-memory-cue": "Memory cue & test",
            "clear-memory-loop": "Memory loop",
            "clear-hot-loop": "Hot loop B",
        }
        if name in clear_names or name == "clear-all-marks":
            for mark in first.findall("POSITION_MARK"):
                if name == "clear-all-marks" or mark.get("Name") == clear_names[name]:
                    first.remove(mark)
        if name == "clear-grid":
            for tempo in first.findall("TEMPO"):
                first.remove(tempo)
        if name in ("playlist-order", "combined-edit", "rekordbox-edit"):
            set_order(variant, ("101", "202"))
        if name == "playlist-clear":
            set_order(variant, ())
        if name == "combined-edit":
            first.set("Tonality", "Dm")
        if name == "rekeyed":
            mapping = {"101": "1001", "202": "2002"}
            for element in variant.findall("COLLECTION/TRACK"):
                element.set("TrackID", mapping[element.get("TrackID")])
            for element in variant.findall(".//NODE/TRACK"):
                element.set("Key", mapping[element.get("Key")])
        if name == "location-keys":
            locations = {element.get("TrackID"): element.get("Location") for element in variant.findall("COLLECTION/TRACK")}
            for node in variant.findall(".//NODE[@Type='1']"):
                node.set("KeyType", "1")
                for element in node.findall("TRACK"):
                    element.set("Key", locations[element.get("Key")])
        if name == "rekordbox-edit":
            second = track(variant, "202")
            second.set("AverageBpm", "130.00")
            second.set("Tonality", "Gm")
            second.find("TEMPO").attrib.update({"Inizio": "0.500", "Bpm": "130.00", "Battito": "2"})
            second.find("./POSITION_MARK[@Num='0']").set("Start", "3.250")
            second.find("./POSITION_MARK[@Num='-1']").attrib.update({"Start": "16.500", "End": "19.500"})
        update_counts(variant)
        variants[name] = variant
    return variants


def write_audio(path, frequency, grids):
    beats = []
    for index, grid in enumerate(grids):
        end = grids[index + 1]["start"] if index + 1 < len(grids) else DURATION
        beat = grid["start"]
        while beat < end:
            beats.append(round(beat * SAMPLE_RATE))
            beat += 60 / grid["bpm"]
    pulse_frames = round(0.025 * SAMPLE_RATE)
    pulse = [round(1500 * (1 - index / pulse_frames) * math.sin(2 * math.pi * frequency * index / SAMPLE_RATE)) for index in range(pulse_frames)]
    with Path(path).open("xb") as raw:
        with wave.open(raw, "wb") as output:
            output.setnchannels(2)
            output.setsampwidth(2)
            output.setframerate(SAMPLE_RATE)
            cursor = 0
            for start in beats:
                if start < cursor:
                    continue
                output.writeframesraw(b"\x00" * ((start - cursor) * 4))
                length = min(pulse_frames, DURATION * SAMPLE_RATE - start)
                output.writeframesraw(b"".join(struct.pack("<hh", sample, sample) for sample in pulse[:length]))
                cursor = start + length
            output.writeframesraw(b"\x00" * ((DURATION * SAMPLE_RATE - cursor) * 4))


def prepare(output=None):
    original = read_xml(FIXTURE)
    snapshot(original)
    if output is None:
        root = Path(tempfile.mkdtemp(prefix="generik-rekordbox-", dir=Path(tempfile.gettempdir()).resolve()))
    else:
        root = plain_path(output)
        require(root.parent.is_dir(), "The sandbox parent directory must already exist.")
        require(not root.exists(), "The output directory already exists. Choose a new sandbox.")
        root.mkdir(mode=0o700)
    for name in ("audio", "xml", "exports", "reports"):
        (root / name).mkdir()
    media = root / "audio" / "GenErik Sync"
    media.mkdir()
    audio_paths = (media / "grid and cue.wav", media / "second + café #2 %.wav")
    variants = make_variants(original, audio_paths)
    baseline = snapshot(variants["seed"])
    audio = []
    for index, path in enumerate(audio_paths):
        write_audio(path, 660 + index * 220, baseline["tracks"][location_key(file_url(path))]["grids"])
        audio.append({"path": str(path.relative_to(root)), "sha256": sha256(path), "duration_seconds": DURATION})
    cases = {}
    for name, document in variants.items():
        snapshot(document)
        path = root / "xml" / (name + ".xml")
        write_new(path, xml_text(document))
        cases[name] = {
            "path": str(path.relative_to(root)),
            "sha256": sha256(path),
            "description": CASES[name],
            "role": "reverse_direction_oracle" if name == "rekordbox-edit" else "import_probe",
        }
    manifest = {
        "schema_version": SCHEMA,
        "purpose": "disposable-rekordbox-roundtrip",
        "root": str(root),
        "fixture_commit": FIXTURE_COMMIT,
        "fixture_sha256": sha256(FIXTURE),
        "harness_sha256": sha256(Path(__file__)),
        "sample_rate": SAMPLE_RATE,
        "audio": audio,
        "cases": cases,
        "interoperability": "not_run",
        "automatic_sync": "not_tested",
    }
    write_new(root / MARKER, json_text(manifest))
    rows = [
        "# Disposable rekordbox cases",
        "",
        "Generated files are test inputs and expectations. They are not observed application exports.",
        "Run the Mac procedure in docs/testing/rekordbox-roundtrip.md in a separate disposable macOS user.",
        "Each variant starts from seed. Restore and verify seed before each independent case.",
        "Missing XML marks are expected final states, not proven deletion commands.",
        "Re-import each probe twice, restart and export each time; preserve native IDs from pre-import.xml.",
        "Do not import rekordbox-edit.xml for the reverse-direction check. Make those edits in rekordbox.",
        "",
        "| Case | Change from seed |",
        "| --- | --- |",
    ]
    rows.extend("| " + name + " | " + description + " |" for name, description in CASES.items())
    write_new(root / "CASES.md", "\n".join(rows) + "\n")
    return root


def load_sandbox(path):
    root = plain_path(path)
    marker = contained_path(root, MARKER)
    with marker.open(encoding="utf-8") as handle:
        manifest = json.load(handle)
    require(manifest.get("schema_version") == SCHEMA and manifest.get("purpose") == "disposable-rekordbox-roundtrip", "Unrecognised sandbox manifest.")
    require(manifest.get("root") == str(root), "The sandbox has moved. Generate a new sandbox at its final location.")
    require(set(manifest.get("cases", {})) == set(CASES), "The sandbox case inventory has changed.")
    require(len(manifest.get("audio", [])) == 2, "The sandbox must contain two disposable audio files.")
    for entry in [*manifest["audio"], *manifest["cases"].values()]:
        file = contained_path(root, entry["path"])
        require(file.is_file() and sha256(file) == entry["sha256"], "Generated file changed or is missing: " + str(file))
    return root, manifest


def export_path(root, value):
    path = contained_path(root, value)
    require(root / "exports" in path.parents, "Copy the XML export into this sandbox's exports directory.")
    require(path.is_file(), "Export file is missing: " + str(path))
    return path


def sandbox_media_locations(root, manifest):
    return {location_key(file_url(contained_path(root, entry["path"]))) for entry in manifest["audio"]}


def hot_cue_probe(sandbox, before, track_id, position_ms, actual=None):
    """Stage one existing Hot Cue A move or verify its read-back."""
    root, manifest = load_sandbox(sandbox)
    before_path = export_path(root, before)
    baseline, before_digest = read_xml_with_digest(before_path)
    tracks = snapshot(baseline)["tracks"]
    require(set(tracks) == sandbox_media_locations(root, manifest), "Export must reference only this sandbox audio.")
    require(all(row["id"] is not None for row in tracks.values()), "Both tracks must have native TrackIDs.")
    require(0 <= position_ms < DURATION * 1000, "Cue position must be inside the fixture audio.")
    expected = copy.deepcopy(baseline)
    selected = track(expected, str(int(track_id)))
    require(selected is not None, "The exported TrackID was not found.")
    cue = selected.find("./POSITION_MARK[@Num='0']")
    require(cue is not None and cue.get("Type") == "0", "Place an ordinary Hot Cue on pad A before export.")
    seconds = position_ms / 1000
    require(not close_number(number(cue, "Start"), seconds, 0.001), "Move Hot Cue A by more than 1 ms.")
    cue.set("Start", f"{seconds:.3f}")
    content = xml_text(expected)
    expected_path = contained_path(root, "xml/hot-cue-probe.xml")
    if actual is None:
        write_new(expected_path, content)
        return expected_path, None

    actual_path = export_path(root, actual)
    require(
        not any(os.path.samefile(actual_path, path) for path in (before_path, expected_path)),
        "Use a separate export after restart.",
    )
    expected_digest = sha256(expected_path)
    require(expected_digest == hashlib.sha256(content.encode("utf-8")).hexdigest(),
            "Staged XML does not match this baseline and cue move.")
    observed, actual_digest = read_xml_with_digest(actual_path)
    report = compare_documents(expected, observed, baseline)
    product = baseline.find("PRODUCT")
    observed_product = observed.find("PRODUCT")
    version = product.get("Version") if product is not None else None
    checked_version = observed_product.get("Version") if observed_product is not None else None
    version_matches = bool(version) and version == checked_version
    report["checks"].append({
        "category": "structure", "subject": "exported application version",
        "status": "pass" if version_matches else "fail", "expected": version, "actual": checked_version,
    })
    if not version_matches:
        report["status"] = "fail"
    report.update({
        "case": "hot-cue-probe",
        "track_id": int(track_id),
        "position_ms": position_ms,
        "media_integrity": "pass",
        "comparator_sha256": sha256(Path(__file__)),
        "inputs": {
            "before": {"path": str(before_path.relative_to(root)), "sha256": before_digest},
            "expected": {"path": str(expected_path.relative_to(root)), "sha256": expected_digest},
            "actual": {"path": str(actual_path.relative_to(root)), "sha256": actual_digest},
        },
    })
    report_path = contained_path(root, "reports/hot-cue-probe-" + uuid.uuid4().hex[:12] + ".json")
    write_new(report_path, json_text(report))
    return report_path, report


def compare_exports(sandbox, case, actual, before, report_name=None, time_tolerance_ms=1.0, bpm_tolerance=0.01):
    root, manifest = load_sandbox(sandbox)
    require(case in manifest["cases"], "Unknown case: " + case)
    files = {"actual": export_path(root, actual), "before": export_path(root, before)}
    require(not os.path.samefile(files["actual"], files["before"]), "Before and actual must be separate export files.")
    expected_path = contained_path(root, manifest["cases"][case]["path"])
    expected, expected_digest = read_xml_with_digest(expected_path)
    require(expected_digest == manifest["cases"][case]["sha256"], "Expected XML changed during comparison.")
    expected_locations = set(snapshot(expected)["tracks"])
    media_locations = sandbox_media_locations(root, manifest)
    require(expected_locations == media_locations, "Expected XML must reference only this sandbox's audio.")
    actual_document, actual_digest = read_xml_with_digest(files["actual"])
    before_document, before_digest = read_xml_with_digest(files["before"])
    report = compare_documents(expected, actual_document, before_document, time_tolerance_ms / 1000, bpm_tolerance)
    input_digests = {"expected": expected_digest, "actual": actual_digest, "before": before_digest}
    report.update({
        "case": case,
        "description": manifest["cases"][case]["description"],
        "fixture_commit": manifest["fixture_commit"],
        "fixture_sha256": manifest["fixture_sha256"],
        "generator_sha256": manifest["harness_sha256"],
        "comparator_sha256": sha256(Path(__file__)),
        "inputs": {
            label: {"path": str(path.relative_to(root)), "sha256": input_digests[label]}
            for label, path in {"expected": expected_path, **files}.items()
        },
        "media_integrity": "pass",
        "interoperability": "requires the recorded Mac procedure; XML contents alone do not establish provenance",
    })
    if report_name is None:
        report_name = case + "-" + uuid.uuid4().hex[:12] + ".json"
    require(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*\.json", report_name) is not None, "Report name must be a plain .json filename.")
    report_path = contained_path(root, "reports/" + report_name)
    write_new(report_path, json_text(report))
    return report, report_path


def main(argv=None):
    parser = argparse.ArgumentParser(description="Generate disposable rekordbox fixtures and compare explicit XML exports. No DJ application or database is opened.")
    commands = parser.add_subparsers(dest="command", required=True)
    generate = commands.add_parser("prepare", help="Create a new sandbox with WAVs, XML variants and a manifest.")
    generate.add_argument("--output", help="New directory under an existing parent; existing paths are refused.")
    compare = commands.add_parser("compare", help="Compare a case with two separate exports from the disposable collection.")
    compare.add_argument("--sandbox", required=True)
    compare.add_argument("--case", choices=tuple(CASES), required=True)
    compare.add_argument("--actual", required=True, help="Export under sandbox/exports, relative to the sandbox or absolute.")
    compare.add_argument("--before", required=True, help="Earlier native export for identity continuity, under sandbox/exports.")
    compare.add_argument("--report", help="New .json filename under sandbox/reports; never overwrites a report.")
    compare.add_argument("--time-tolerance-ms", type=float, default=1.0)
    compare.add_argument("--bpm-tolerance", type=float, default=0.01)
    probe = commands.add_parser("hot-cue-probe", help="Stage a move of Hot Cue A or compare its read-back.")
    probe.add_argument("--sandbox", required=True)
    probe.add_argument("--before", required=True, help="Native export under sandbox/exports.")
    probe.add_argument("--track-id", required=True, type=int, help="Existing exported TrackID.")
    probe.add_argument("--position-ms", required=True, type=int, help="New cue position in milliseconds.")
    probe.add_argument("--actual", help="Separate native export after restart, under sandbox/exports.")
    arguments = parser.parse_args(argv)
    try:
        if arguments.command == "prepare":
            print(prepare(arguments.output))
            return 0
        if arguments.command == "hot-cue-probe":
            path, report = hot_cue_probe(
                arguments.sandbox, arguments.before, arguments.track_id, arguments.position_ms, arguments.actual
            )
            if report is None:
                print(path)
                return 0
        else:
            report, path = compare_exports(
                arguments.sandbox,
                arguments.case,
                arguments.actual,
                arguments.before,
                arguments.report,
                arguments.time_tolerance_ms,
                arguments.bpm_tolerance,
            )
        print(report["status"].upper() + ": " + str(path))
        for check in report["checks"]:
            if check["status"] == "fail":
                print(check["category"] + ": " + check["subject"])
                print("  expected: " + json.dumps(check["expected"], ensure_ascii=False))
                print("  actual:   " + json.dumps(check["actual"], ensure_ascii=False))
        print(report["evidence"])
        return 0 if report["status"] == "pass" else 1
    except (HarnessError, OSError, ValueError, KeyError, TypeError) as error:
        print("ERROR: " + str(error), file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
