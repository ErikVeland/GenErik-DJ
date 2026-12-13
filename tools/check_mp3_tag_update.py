"""Verify a leading ID3v2 tag edit on disposable MP3 copies."""

import argparse
from collections.abc import Iterable
from dataclasses import asdict, dataclass, field
from hashlib import sha256
import json
from os import fstat
from pathlib import Path
from stat import S_ISREG
from typing import BinaryIO, Optional


MPEG1_BITRATES = (0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320)
MPEG2_BITRATES = (0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160)
SAMPLE_RATES = (44_100, 48_000, 32_000)
SAMPLE_RATE_DIVISORS = (4, 0, 2, 1)
READ_SIZE = 256 * 1024
GEOB_HEADER_LIMIT = 4096


class MP3TagCheckError(ValueError):
    """The tool could not verify a tag-only edit."""


@dataclass(frozen=True)
class MP3TagCheck:
    original_tag_bytes: int
    edited_tag_bytes: int
    encoded_bytes: int
    frames: int
    encoded_sha256: str
    changed_geob: Optional[tuple[str, ...]] = None


@dataclass(frozen=True)
class ID3ObjectPayload:
    frame_offset: int
    payload_offset: int
    size: int


@dataclass
class ID3Tag:
    end: int = 0
    version: int = 0
    protected_frames: list[bytes] = field(default_factory=list)
    named_objects: dict[str, bytes] = field(default_factory=dict)
    named_payloads: dict[str, ID3ObjectPayload] = field(default_factory=dict)


def read_exact(file: BinaryIO, count: int) -> bytes:
    data = file.read(count)
    if len(data) != count:
        raise MP3TagCheckError("The file ended before the expected boundary.")
    return data


def file_state(file: BinaryIO) -> tuple[int, int, int]:
    state = fstat(file.fileno())
    if not S_ISREG(state.st_mode):
        raise MP3TagCheckError("Use a regular MP3 file.")
    return state.st_size, state.st_mtime_ns, state.st_ctime_ns


def syncsafe_integer(data: bytes) -> int:
    value = 0
    for byte in data:
        if byte > 0x7F:
            raise MP3TagCheckError("The ID3 tag size contains an invalid byte.")
        value = (value << 7) | byte
    return value


def geob_description(file: BinaryIO, length: int, flags: bytes, version: int) -> tuple[str, bytes, str, int]:
    if flags != bytes(2):
        raise MP3TagCheckError("A GEOB frame uses unsupported flags.")
    start = file.tell()
    data = read_exact(file, min(length, GEOB_HEADER_LIMIT))
    file.seek(start)
    codecs = ("latin-1", "utf-16", "utf-16-be", "utf-8")
    encoding = data[0]
    if encoding >= len(codecs) or (version == 3 and encoding > 1):
        raise MP3TagCheckError("A GEOB description uses an unsupported encoding.")
    mime, separator, text = data[1:].partition(b"\0")
    if not separator or not mime:
        raise MP3TagCheckError("A GEOB frame has an invalid media type.")
    width = 2 if encoding in (1, 2) else 1
    terminator = bytes(width)
    try:
        strings = []
        for _ in range(2):
            end = next((index for index in range(0, len(text), width)
                        if text[index:index + width] == terminator), None)
            if end is None:
                raise MP3TagCheckError("A GEOB filename or description has no terminator.")
            strings.append(text[:end].decode(codecs[encoding]))
            text = text[end + width:]
    except UnicodeDecodeError as error:
        raise MP3TagCheckError("A GEOB filename or description has invalid text.") from error
    filename, description = strings
    return description, mime, filename, len(data) - len(text)


def read_frame_digest(file: BinaryIO, header: bytes, length: int) -> bytes:
    digest = sha256(header)
    for offset in range(0, length, READ_SIZE):
        digest.update(read_exact(file, min(READ_SIZE, length - offset)))
    return digest.digest()


def read_id3_tag(file: BinaryIO, size: int, allowed_geob: Optional[set[str]]) -> ID3Tag:
    header = file.read(10)
    if not header.startswith(b"ID3"):
        return ID3Tag()
    if len(header) != 10 or header[3] not in (3, 4) or header[4:6] != b"\x00\x00":
        raise MP3TagCheckError("The ID3 tag version or flags are unsupported.")
    end = 10 + syncsafe_integer(header[6:])
    if end > size - 4:
        raise MP3TagCheckError("The leading ID3 tag extends beyond the audio boundary.")
    tag = ID3Tag(end, header[3])
    seen_objects = set()
    while file.tell() < end:
        frame_offset = file.tell()
        remaining = end - frame_offset
        frame = read_exact(file, min(10, remaining))
        if frame[0] == 0:
            if any(frame):
                raise MP3TagCheckError("The ID3 tag contains invalid padding.")
            while file.tell() < end:
                if any(read_exact(file, min(READ_SIZE, end - file.tell()))):
                    raise MP3TagCheckError("The ID3 tag contains invalid padding.")
            return tag
        if len(frame) < 10 or not all(byte in b"ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789" for byte in frame[:4]):
            raise MP3TagCheckError("The ID3 tag contains an invalid frame header.")
        length = int.from_bytes(frame[4:8], "big") if tag.version == 3 else syncsafe_integer(frame[4:8])
        if not 0 < length <= end - file.tell():
            raise MP3TagCheckError("The ID3 frame extends beyond the tag.")
        if allowed_geob is None:
            file.seek(length, 1)
            continue
        if frame[:4] == b"GEOB":
            name, mime, filename, payload_start = geob_description(file, length, frame[8:10], tag.version)
            if name in seen_objects:
                raise MP3TagCheckError("The ID3 tag contains duplicate GEOB descriptions.")
            seen_objects.add(name)
            if name in allowed_geob:
                if mime != b"application/octet-stream" or filename:
                    raise MP3TagCheckError("An allowed GEOB frame must use application/octet-stream and an empty filename.")
                tag.named_payloads[name] = ID3ObjectPayload(frame_offset, file.tell() + payload_start, length - payload_start)
                tag.named_objects[name] = read_frame_digest(file, frame, length)
                continue
        tag.protected_frames.append(read_frame_digest(file, frame, length))
    return tag


def frame_length(header: bytes) -> int:
    bits = int.from_bytes(header, "big")
    version = (bits >> 19) & 3
    layer = (bits >> 17) & 3
    bitrate_index = (bits >> 12) & 15
    sample_rate_index = (bits >> 10) & 3
    padding = (bits >> 9) & 1
    if (bits >> 21 != 0x7FF or version == 1 or layer != 1
            or bitrate_index in (0, 15) or sample_rate_index == 3):
        raise MP3TagCheckError("The file contains an invalid or unsupported MPEG Layer III frame.")
    bitrate = (MPEG1_BITRATES if version == 3 else MPEG2_BITRATES)[bitrate_index]
    sample_rate = SAMPLE_RATES[sample_rate_index] // SAMPLE_RATE_DIVISORS[version]
    coefficient = 144_000 if version == 3 else 72_000
    return coefficient * bitrate // sample_rate + padding


def audio_layout(file: BinaryIO, start: int, size: int) -> tuple[int, int]:
    offset = start
    frames = 0
    while offset < size:
        file.seek(offset)
        header = read_exact(file, 4)
        if size - offset == 128 and header.startswith(b"TAG"):
            break
        offset += frame_length(header)
        if offset > size:
            raise MP3TagCheckError("An MPEG frame extends beyond the end of the file.")
        frames += 1
    if frames == 0:
        raise MP3TagCheckError("The file contains no MPEG audio frames.")
    return offset - start, frames


def verify_tag_update(original: Path, edited: Path, *, allowed_geob: Optional[Iterable[str]] = None) -> MP3TagCheck:
    """Compare all bytes after the leading ID3v2 tag without modifying either file."""
    if not original.is_file() or not edited.is_file():
        raise MP3TagCheckError("Use two regular MP3 files.")
    allowed = set(allowed_geob) if allowed_geob is not None else None
    if allowed is not None and any(not name or "\0" in name for name in allowed):
        raise MP3TagCheckError("Use complete GEOB descriptions without null characters.")
    with original.open("rb") as before, edited.open("rb") as after:
        before_state, after_state = file_state(before), file_state(after)
        before_tag = read_id3_tag(before, before_state[0], allowed)
        after_tag = read_id3_tag(after, after_state[0], allowed)
        changed = None
        if allowed is not None:
            if before_tag.version and after_tag.version and before_tag.version != after_tag.version:
                raise MP3TagCheckError("The ID3 tag version changed.")
            if before_tag.protected_frames != after_tag.protected_frames:
                raise MP3TagCheckError("Protected ID3 frames changed.")
            changed = tuple(sorted(name for name in allowed
                                   if before_tag.named_objects.get(name) != after_tag.named_objects.get(name)))
        original_tag, edited_tag = before_tag.end, after_tag.end
        encoded_bytes, frames = audio_layout(before, original_tag, before_state[0])
        protected_bytes = before_state[0] - original_tag
        if protected_bytes != after_state[0] - edited_tag:
            raise MP3TagCheckError("Bytes outside the leading ID3 tag changed.")
        before.seek(original_tag)
        after.seek(edited_tag)
        digest = sha256()
        for offset in range(0, protected_bytes, READ_SIZE):
            size = min(READ_SIZE, protected_bytes - offset)
            source = read_exact(before, size)
            if source != read_exact(after, size):
                raise MP3TagCheckError("Bytes outside the leading ID3 tag changed.")
            digest.update(source[:max(0, encoded_bytes - offset)])
        if file_state(before) != before_state or file_state(after) != after_state:
            raise MP3TagCheckError("A file changed during verification.")
    return MP3TagCheck(original_tag, edited_tag, encoded_bytes, frames, digest.hexdigest(), changed)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("edited", type=Path)
    parser.add_argument("--allow-geob", action="append", help="GEOB description that may change. Repeat for each frame.")
    arguments = parser.parse_args()
    try:
        result = verify_tag_update(arguments.original, arguments.edited, allowed_geob=arguments.allow_geob)
    except (MP3TagCheckError, OSError) as error:
        parser.exit(1, f"{error}\n")
    receipt = asdict(result)
    if result.changed_geob is None:
        del receipt["changed_geob"]
    print(json.dumps(receipt, indent=2))


if __name__ == "__main__":
    main()
