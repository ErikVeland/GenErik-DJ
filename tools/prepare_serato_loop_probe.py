#!/usr/bin/env python3
"""Prepare a saved-loop edit for a disposable Serato MP3 capture."""

import argparse
from base64 import b64decode, b64encode
from binascii import Error as Base64Error
from dataclasses import asdict
import json
from os import fstat, link
from os.path import samestat
from pathlib import Path
from shutil import copyfileobj
from struct import pack, unpack_from
from tempfile import TemporaryDirectory
from typing import BinaryIO, Optional

from check_mp3_tag_update import (
    ID3Tag, MP3TagCheck, MP3TagCheckError, READ_SIZE, file_state, read_exact, read_id3_tag,
    syncsafe_integer, verify_tag_update,
)


MARKERS2 = "Serato Markers2"
LEGACY_MARKERS = "Serato Markers_"
MARKERS2_VERSION = b"\x01\x01"
LEGACY_HEADER = b"\x02\x05" + pack(">I", 14)
LEGACY_ENTRY_BYTES = 22
LEGACY_BYTES = len(LEGACY_HEADER) + 14 * LEGACY_ENTRY_BYTES + 4
MAX_POSITION = 0xFF_FFFF
MAX_TAG_BYTES = 1024 * 1024
LOOP_OBJECTS = {MARKERS2: MAX_TAG_BYTES, LEGACY_MARKERS: LEGACY_BYTES}


class SeratoLoopProbeError(ValueError):
    """The capture cannot support a matching edit in both tags."""


def decode_markers2(tag: bytes) -> bytes:
    if not tag.startswith(MARKERS2_VERSION) or len(tag) > MAX_TAG_BYTES:
        raise SeratoLoopProbeError("Use a Markers2 version 01 01 capture up to 1 MiB.")
    text = tag[2:].rstrip(b"\0").replace(b"\n", b"")
    if len(text) % 4 == 1 and text.endswith(b"A"):
        # The historical loop capture omits the last zero sextet of the terminator.
        text += b"A"
    try:
        decoded = b64decode(text + b"=" * (-len(text) % 4), validate=True)
    except Base64Error as error:
        raise SeratoLoopProbeError("Cannot decode the Markers2 tag.") from error
    if not decoded.startswith(MARKERS2_VERSION):
        raise SeratoLoopProbeError("The decoded Markers2 version is unsupported.")
    return decoded


def loop_record(decoded: bytes, slot: int) -> tuple[int, int, int]:
    cursor = len(MARKERS2_VERSION)
    selected = None
    while cursor < len(decoded) and decoded[cursor] != 0:
        separator = decoded.find(b"\0", cursor)
        if separator < 0 or separator + 5 > len(decoded):
            raise SeratoLoopProbeError("The Markers2 entry header is incomplete.")
        length_offset = separator + 1
        length, = unpack_from(">I", decoded, length_offset)
        start = length_offset + 4
        end = start + length
        if end >= len(decoded):
            raise SeratoLoopProbeError("The Markers2 entry exceeds the tag.")
        if decoded[cursor:separator] == b"LOOP":
            if length < 21:
                raise SeratoLoopProbeError("The Markers2 loop entry is incomplete.")
            if decoded[start + 1] == slot:
                if selected is not None:
                    raise SeratoLoopProbeError("The Markers2 tag repeats the selected loop slot.")
                selected = length_offset, start, end
        cursor = end
    if decoded[cursor:] != b"\0":
        raise SeratoLoopProbeError("The Markers2 tag has an invalid terminator.")
    if selected is None:
        raise SeratoLoopProbeError("Select an existing Markers2 loop slot.")
    return selected


def edit_saved_loop(markers: bytes, legacy: bytes, *, slot: int, start_ms: int, end_ms: int,
                    locked: Optional[bool] = None, name: Optional[str] = None) -> tuple[bytes, bytes]:
    """Edit an existing loop after checking that its two copies agree."""
    if not 0 <= slot < 9 or not 0 <= start_ms < end_ms <= MAX_POSITION:
        raise SeratoLoopProbeError("Use a slot from 0 to 8 and ordered positions within the 24-bit millisecond range.")
    if not legacy.startswith(LEGACY_HEADER) or len(legacy) != LEGACY_BYTES:
        raise SeratoLoopProbeError("Use the captured 14-entry legacy layout.")
    decoded = decode_markers2(markers)
    length_offset, start, end = loop_record(decoded, slot)
    loop = decoded[start:end]
    old_start, old_end = unpack_from(">II", loop, 2)
    old_name = loop[20:-1]
    if loop[0] or loop[19] not in (0, 1) or not loop.endswith(b"\0") or b"\0" in old_name:
        raise SeratoLoopProbeError("The selected Markers2 loop uses an unsupported layout.")
    try:
        old_name.decode("utf-8")
        new_name = old_name if name is None else name.encode("utf-8")
    except UnicodeError as error:
        raise SeratoLoopProbeError("Use a UTF-8 loop name.") from error
    if b"\0" in new_name or len(new_name) > 0x7FEB:
        raise SeratoLoopProbeError("Use a loop name up to 32,747 bytes without null characters.")

    legacy_offset = len(LEGACY_HEADER) + (5 + slot) * LEGACY_ENTRY_BYTES
    entry = legacy[legacy_offset:legacy_offset + LEGACY_ENTRY_BYTES]
    if entry[0] or entry[5] or entry[20] != 3 or entry[21] not in (0, 1):
        raise SeratoLoopProbeError("Select a populated legacy loop slot.")
    try:
        prior = syncsafe_integer(entry[1:5]), syncsafe_integer(entry[6:10]), entry[21]
    except MP3TagCheckError as error:
        raise SeratoLoopProbeError("The legacy loop position has an invalid byte.") from error
    if prior != (old_start, old_end, loop[19]) or not 0 <= old_start < old_end <= MAX_POSITION:
        raise SeratoLoopProbeError("The two marker tags disagree on the existing loop.")

    lock = loop[19] if locked is None else int(locked)
    replacement = loop[:2] + pack(">II", start_ms, end_ms) + loop[10:19] + bytes((lock,)) + new_name + b"\0"
    if replacement == loop:
        return markers, legacy
    decoded = decoded[:length_offset] + pack(">I", len(replacement)) + replacement + decoded[end:]
    text = b64encode(decoded).rstrip(b"=")
    wrapped = b"\n".join(text[i:i + 72] for i in range(0, len(text), 72))
    modern = (MARKERS2_VERSION + wrapped).ljust(len(markers), b"\0")
    if len(modern) > MAX_TAG_BYTES:
        raise SeratoLoopProbeError("The edited Markers2 tag exceeds 1 MiB.")

    updated = bytearray(legacy)
    for offset, position in ((legacy_offset + 1, start_ms), (legacy_offset + 6, end_ms)):
        updated[offset:offset + 4] = bytes((position >> shift) & 0x7F for shift in (21, 14, 7, 0))
    updated[legacy_offset + 21] = lock
    return modern, bytes(updated)


def read_loop_payloads(source: BinaryIO, tag: ID3Tag) -> tuple[bytes, bytes]:
    if tag.named_payloads.keys() != LOOP_OBJECTS.keys():
        raise SeratoLoopProbeError("Both mirrored Serato markers must be present.")
    payloads = []
    for name, limit in LOOP_OBJECTS.items():
        payload = tag.named_payloads[name]
        if payload.size > limit:
            raise SeratoLoopProbeError("A Serato markers payload exceeds its supported size.")
        source.seek(payload.payload_offset)
        payloads.append(read_exact(source, payload.size))
    return payloads[0], payloads[1]


def syncsafe_size(size: int) -> bytes:
    if not 0 <= size < 1 << 28:
        raise SeratoLoopProbeError("The edited tag exceeds the ID3 size limit.")
    return bytes(size >> shift & 0x7F for shift in (21, 14, 7, 0))


def copy_loop_edit(source: BinaryIO, output: BinaryIO, tag: ID3Tag, replacements: tuple[bytes, bytes]) -> None:
    edits = []
    size_change = 0
    for name, replacement in zip(LOOP_OBJECTS, replacements):
        payload = tag.named_payloads[name]
        frame_size = payload.payload_offset - payload.frame_offset - 10 + len(replacement)
        frame_size_bytes = frame_size.to_bytes(4, "big") if tag.version == 3 else syncsafe_size(frame_size)
        edits.append((payload.frame_offset + 4, 4, frame_size_bytes))
        edits.append((payload.payload_offset, payload.size, replacement))
        size_change += len(replacement) - payload.size
    edits.append((6, 4, syncsafe_size(tag.end - 10 + size_change)))

    source.seek(0)
    for offset, size, replacement in sorted(edits):
        remaining = offset - source.tell()
        while remaining > 0:
            chunk = read_exact(source, min(READ_SIZE, remaining))
            output.write(chunk)
            remaining -= len(chunk)
        source.seek(size, 1)
        output.write(replacement)
    copyfileobj(source, output, READ_SIZE)


def stage_loop_mp3(original: Path, output: Path, *, slot: int, start_ms: int, end_ms: int,
                   locked: Optional[bool] = None, name: Optional[str] = None) -> MP3TagCheck:
    """Publish a verified copy at a new path after editing one saved loop."""
    if original.suffix.lower() != ".mp3" or output.suffix.lower() != ".mp3":
        raise SeratoLoopProbeError("Use MP3 paths for the original and the staged copy.")
    if output.exists() or output.is_symlink():
        raise FileExistsError("Choose a new path for the staged MP3 copy.")
    with original.open("rb") as source, TemporaryDirectory(dir=output.parent) as folder:
        original_identity = fstat(source.fileno())
        before = file_state(source)
        tag = read_id3_tag(source, before[0], set(LOOP_OBJECTS))
        markers = read_loop_payloads(source, tag)
        replacements = edit_saved_loop(*markers, slot=slot, start_ms=start_ms, end_ms=end_ms, locked=locked, name=name)
        if markers == replacements:
            raise SeratoLoopProbeError("The requested edit does not change the saved loop.")
        staged = Path(folder) / "staged.mp3"
        with staged.open("xb") as target:
            copy_loop_edit(source, target, tag, replacements)
        receipt = verify_tag_update(original, staged, allowed_geob=LOOP_OBJECTS)
        with staged.open("rb") as target:
            actual_tag = read_id3_tag(target, file_state(target)[0], set(LOOP_OBJECTS))
            if read_loop_payloads(target, actual_tag) != replacements:
                raise SeratoLoopProbeError("The staged markers differ from the intended loop edit.")
        if file_state(source) != before or not samestat(original_identity, original.stat()):
            raise SeratoLoopProbeError("The original MP3 changed during staging.")
        link(staged, output)
    return receipt


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("capture", type=Path, help="Capture directory or MP3 input when staging a copy.")
    parser.add_argument("--output-mp3", type=Path, help="New path for a verified disposable MP3 copy.")
    parser.add_argument("--slot", type=int, required=True, help="Zero-based saved-loop slot.")
    parser.add_argument("--start-ms", type=int, required=True)
    parser.add_argument("--end-ms", type=int, required=True)
    parser.add_argument("--locked", action=argparse.BooleanOptionalAction)
    parser.add_argument("--name")
    args = parser.parse_args()
    edit = dict(slot=args.slot, start_ms=args.start_ms, end_ms=args.end_ms, locked=args.locked, name=args.name)
    try:
        if args.output_mp3 is not None:
            print(json.dumps(asdict(stage_loop_mp3(args.capture, args.output_mp3, **edit)), indent=2))
            return
        with (args.capture / (MARKERS2 + ".octet-stream")).open("rb") as file:
            markers = file.read(MAX_TAG_BYTES + 1)
        with (args.capture / (LEGACY_MARKERS + ".octet-stream")).open("rb") as file:
            legacy = file.read(LEGACY_BYTES + 1)
        modern, legacy = edit_saved_loop(markers, legacy, **edit)
    except (OSError, MP3TagCheckError, SeratoLoopProbeError) as error:
        parser.exit(1, f"{error}\n")
    print(json.dumps({MARKERS2: b64encode(modern).decode("ascii"),
                      LEGACY_MARKERS: b64encode(legacy).decode("ascii")}, indent=2))


if __name__ == "__main__":
    main()
