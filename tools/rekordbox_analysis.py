"""Read beatgrid evidence from closed rekordbox analysis captures."""

from dataclasses import dataclass
from hashlib import sha256
from itertools import zip_longest
import os
from pathlib import Path
from stat import S_ISREG
import struct
from typing import Optional

from rekordbox_roundtrip import HarnessError, contained_path


MAX_BYTES = 16 * 1024 * 1024
ENVELOPE = struct.Struct(">4sII")
BEAT = struct.Struct(">HHI")
EXTENDED_HEADER_SIZE = 56
EXTENDED_GRID_LAYOUT = 0x01000002


@dataclass
class GridCapture:
    receipt: dict
    beats: Optional[tuple] = None


def unavailable(issue):
    return GridCapture({"issue": issue})


def read_closed_file(path):
    flags = os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW
    with os.fdopen(os.open(path, flags), "rb") as file:
        before = os.fstat(file.fileno())
        if not S_ISREG(before.st_mode) or before.st_size > MAX_BYTES:
            raise ValueError("Use a regular analysis file no larger than 16 MiB.")
        data = file.read(MAX_BYTES + 1)
        after = path.stat()
        if len(data) != before.st_size or (
            before.st_dev, before.st_ino, before.st_size, before.st_mtime_ns, before.st_ctime_ns
        ) != (
            after.st_dev, after.st_ino, after.st_size, after.st_mtime_ns, after.st_ctime_ns
        ):
            raise ValueError("Analysis file changed during the read.")
    return data


def read_tags(data, grid_tag):
    if len(data) < ENVELOPE.size:
        raise ValueError("Invalid analysis file header.")
    name, offset, size = ENVELOPE.unpack_from(data)
    if name != b"PMAI" or size != len(data) or not ENVELOPE.size <= offset <= size:
        raise ValueError("Invalid analysis file header.")
    result = {}
    while offset < size:
        if size - offset < ENVELOPE.size:
            raise ValueError("Incomplete analysis tag header.")
        name, header, length = ENVELOPE.unpack_from(data, offset)
        if not ENVELOPE.size <= header <= length <= size - offset:
            raise ValueError("Invalid analysis tag length.")
        if name in (b"PPTH", grid_tag):
            if name in result:
                raise ValueError("Duplicate path or beatgrid tag.")
            result[name] = header, data[offset:offset + length]
        offset += length
    return result


def media_path(path_tag):
    if path_tag is None:
        raise ValueError("Analysis media path tag is missing.")
    header, tag = path_tag
    if header != 16 or struct.unpack_from(">I", tag, 12)[0] != len(tag) - header:
        raise ValueError("Invalid analysis media path length.")
    try:
        path = tag[header:].decode("utf-16be")
    except UnicodeError as error:
        raise ValueError("Invalid analysis media path encoding.") from error
    if not path.endswith("\0") or "\0" in path[:-1]:
        raise ValueError("Invalid analysis media path value.")
    return path[:-1]


def primary_beats(header, tag):
    if header != 24 or (len(tag) - header) != struct.unpack_from(">I", tag, 20)[0] * BEAT.size:
        raise ValueError("Invalid primary beatgrid length.")
    beats = tuple(BEAT.iter_unpack(tag[header:]))
    previous_time = -1
    for bar_beat, tempo, time in beats:
        if not 1 <= bar_beat <= 4 or not tempo or time <= previous_time:
            raise ValueError("Invalid beat in the primary grid.")
        previous_time = time
    return beats


def extended_fields(header, tag):
    if header != EXTENDED_HEADER_SIZE or (len(tag) - header) % 2:
        raise ValueError("Invalid extended beatgrid layout.")
    layout, = struct.unpack_from(">I", tag, 16)
    fields = {"layout": f"{layout:08x}", "grid_sha256": sha256(tag).hexdigest()}
    if layout != EXTENDED_GRID_LAYOUT:
        return fields
    first = BEAT.unpack_from(tag, 24)
    last = BEAT.unpack_from(tag, 32)
    count, checksum = struct.unpack_from(">II", tag, 40)
    if len(tag) - header != count * 2:
        raise ValueError("Invalid extended beatgrid length.")
    return {**fields, "beat_count": count, "first_beat": beat_receipt(first if any(first) else None),
            "last_beat": beat_receipt(last if any(last) else None), "primary_checksum": checksum}


def capture_grid(root, analysis_path, expected_media, normalise_media, extended=False):
    if not analysis_path:
        return unavailable("Native analysis path is missing.")
    parts = analysis_path.removeprefix("/").split("/") if isinstance(analysis_path, str) else []
    if (len(parts) < 3 or parts[:2] != ["PIONEER", "USBANLZ"]
            or any(part in ("", ".", "..") or "\\" in part or "\0" in part for part in parts)
            or not parts[-1].endswith(".DAT") or parts[-1] == ".DAT"):
        return unavailable("Analysis path is outside the capture layout.")
    relative = Path(*parts)
    if extended:
        relative = relative.with_suffix(".EXT")
    grid_tag = b"PQT2" if extended else b"PQTZ"
    try:
        path = contained_path(root, relative)
        data = read_closed_file(path)
    except FileNotFoundError:
        return unavailable("Analysis file is missing.")
    except (OSError, HarnessError):
        return unavailable("Analysis file is inaccessible or unsafe.")
    except ValueError as error:
        return unavailable(str(error))
    try:
        tags = read_tags(data, grid_tag)
        if normalise_media(media_path(tags.get(b"PPTH"))) != expected_media:
            return unavailable("Analysis media path does not match the database.")
        if grid_tag not in tags:
            return unavailable("Extended beatgrid tag is missing." if extended else "Primary beatgrid tag is missing.")
        header, tag = tags[grid_tag]
        receipt = {"file_sha256": sha256(data).hexdigest()}
        if extended:
            receipt.update(extended_fields(header, tag))
            return GridCapture(receipt)
        beats = primary_beats(header, tag)
        receipt.update(beat_count=len(beats), grid_sha256=sha256(tag[header:]).hexdigest())
        return GridCapture(receipt, beats)
    except ValueError as error:
        return unavailable(str(error))


def beat_receipt(beat):
    if beat is None:
        return None
    return dict(zip(("bar_beat", "bpm_x100", "time_ms"), beat))


def compare_grid_pair(primary, extended):
    for capture in (primary, extended):
        if "issue" in capture.receipt:
            return {"status": "unverified", "issue": capture.receipt["issue"]}
    if "primary_checksum" not in extended.receipt:
        return {"status": "unverified", "issue": "Extended beatgrid layout is unsupported."}
    beats = primary.beats
    expected = {
        "beat_count": len(beats),
        "first_beat": beat_receipt(beats[0] if beats else None),
        "last_beat": beat_receipt(beats[-1] if beats else None),
        "primary_checksum": sum(sum(beat) for beat in beats) & 0xffffffff,
    }
    differences = [name for name, value in expected.items() if extended.receipt[name] != value]
    return {"status": "different", "fields": differences} if differences else {"status": "consistent"}


def compare_grids(before, after):
    left, right = before.receipt, after.receipt
    result = {"before": left, "after": right}
    if "issue" in left or "issue" in right:
        return {"status": "unverified", **result}
    if left["grid_sha256"] == right["grid_sha256"]:
        return {"status": "unchanged", **result}
    if before.beats is not None and after.beats is not None:
        for index, (old, new) in enumerate(zip_longest(before.beats, after.beats)):
            if old != new:
                result["first_difference"] = {"index": index, "before": beat_receipt(old), "after": beat_receipt(new)}
                break
    return {"status": "changed", **result}
