"""Verify allowed Vorbis comment edits on disposable native FLAC copies."""

from __future__ import annotations

import argparse
from dataclasses import asdict, dataclass
from hashlib import sha256
from io import BytesIO
import json
from os import fstat
from pathlib import Path
from stat import S_ISREG
import subprocess
from typing import BinaryIO, Iterable


READ_SIZE = 256 * 1024
CHANNEL_LAYOUT = b"WAVEFORMATEXTENSIBLE_CHANNEL_MASK"


class FLACTagCheckError(ValueError):
    """The tool could not verify a tag-only edit."""


@dataclass(frozen=True)
class FLACTagCheck:
    original_audio_offset: int
    edited_audio_offset: int
    encoded_bytes: int
    encoded_sha256: str
    changed_fields: tuple[str, ...]


@dataclass(frozen=True)
class FLACMetadata:
    audio_offset: int
    protected_digest: bytes
    comment_vendor: bytes | None
    comments: tuple[tuple[bytes, bytes], ...]


def read_exact(file: BinaryIO, size: int) -> bytes:
    data = file.read(size)
    if len(data) != size:
        raise FLACTagCheckError("The file ended before the expected FLAC boundary.")
    return data


def file_state(file: BinaryIO) -> tuple[int, int, int]:
    state = fstat(file.fileno())
    if not S_ISREG(state.st_mode):
        raise FLACTagCheckError("Use a regular FLAC file.")
    return state.st_size, state.st_mtime_ns, state.st_ctime_ns


def field_name(name: bytes) -> bytes:
    if not name or any(byte < 0x20 or byte > 0x7D or byte == 0x3D for byte in name):
        raise FLACTagCheckError("A Vorbis comment field name is invalid.")
    return name.upper()


def read_comments(payload: bytes) -> tuple[bytes, tuple[tuple[bytes, bytes], ...]]:
    stream = BytesIO(payload)

    def string() -> bytes:
        size = int.from_bytes(read_exact(stream, 4), "little")
        value = read_exact(stream, size)
        try:
            value.decode("utf-8")
        except UnicodeDecodeError as error:
            raise FLACTagCheckError("A Vorbis comment contains invalid UTF-8.") from error
        return value

    vendor = string()
    count = int.from_bytes(read_exact(stream, 4), "little")
    if count > (len(payload) - stream.tell()) // 6:
        raise FLACTagCheckError("The Vorbis comment count exceeds the block size.")
    fields = []
    for _ in range(count):
        entry = string()
        name, separator, _ = entry.partition(b"=")
        if not separator:
            raise FLACTagCheckError("A Vorbis comment has no field separator.")
        fields.append((field_name(name), entry))
    if stream.tell() != len(payload):
        raise FLACTagCheckError("The Vorbis comment block has extra bytes.")
    return vendor, tuple(fields)


def read_metadata(file: BinaryIO) -> FLACMetadata:
    if read_exact(file, 4) != b"fLaC":
        raise FLACTagCheckError("Use a native FLAC file.")
    protected = sha256()
    vendor = None
    comments: tuple[tuple[bytes, bytes], ...] = ()
    first = True
    while True:
        header = read_exact(file, 4)
        kind = header[0] & 0x7F
        size = int.from_bytes(header[1:], "big")
        if (first and (kind != 0 or size != 34)) or (not first and kind == 0):
            raise FLACTagCheckError("The FLAC STREAMINFO block is invalid.")
        if kind > 6:
            raise FLACTagCheckError("The file has an unsupported FLAC metadata block.")
        payload = read_exact(file, size)
        if kind == 1:
            if any(payload):
                raise FLACTagCheckError("FLAC padding contains nonzero bytes.")
        elif kind == 4:
            if vendor is not None:
                raise FLACTagCheckError("The file has more than one Vorbis comment block.")
            vendor, comments = read_comments(payload)
        else:
            protected.update(bytes((kind,)) + header[1:])
            protected.update(payload)
        if header[0] & 0x80:
            return FLACMetadata(file.tell(), protected.digest(), vendor, comments)
        first = False


def verify_comments(before: FLACMetadata, after: FLACMetadata, allowed: set[bytes]) -> tuple[str, ...]:
    if before.protected_digest != after.protected_digest:
        raise FLACTagCheckError("A protected FLAC metadata block changed.")
    if (before.comment_vendor is not None and after.comment_vendor is not None
            and before.comment_vendor != after.comment_vendor):
        raise FLACTagCheckError("The Vorbis comment vendor string changed.")
    original = [entry for key, entry in before.comments if key not in allowed]
    edited = [entry for key, entry in after.comments if key not in allowed]
    if original != edited:
        raise FLACTagCheckError("A Vorbis comment outside the allowed fields changed.")
    return tuple(
        name.decode("ascii") for name in sorted(allowed)
        if [entry for key, entry in before.comments if key == name]
        != [entry for key, entry in after.comments if key == name]
    )


def validate_audio(file: BinaryIO) -> None:
    file.seek(0)
    try:
        result = subprocess.run(
            ["flac", "--test", "--silent", "-"], stdin=file,
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False,
        )
    except FileNotFoundError as error:
        raise FLACTagCheckError("Install the FLAC command-line tool to validate the audio.") from error
    if result.returncode:
        raise FLACTagCheckError("The FLAC verifier cannot validate the encoded audio.")


def verify_tag_update(original: Path, edited: Path, allowed_fields: Iterable[str] = ()) -> FLACTagCheck:
    """Compare the encoded bytes and preserve metadata outside the named fields."""
    try:
        allowed = {field_name(name.encode("ascii")) for name in allowed_fields}
    except UnicodeEncodeError as error:
        raise FLACTagCheckError("Use ASCII names for the allowed fields.") from error
    if CHANNEL_LAYOUT in allowed:
        raise FLACTagCheckError("The FLAC channel layout is a protected field.")
    if not original.is_file() or not edited.is_file():
        raise FLACTagCheckError("Use two regular FLAC files.")

    with original.open("rb", buffering=0) as before, edited.open("rb", buffering=0) as after:
        original_state, edited_state = file_state(before), file_state(after)
        original_metadata, edited_metadata = read_metadata(before), read_metadata(after)
        fields = verify_comments(original_metadata, edited_metadata, allowed)
        encoded_bytes = original_state[0] - original_metadata.audio_offset
        if encoded_bytes <= 0:
            raise FLACTagCheckError("The FLAC file has no encoded audio.")
        if encoded_bytes != edited_state[0] - edited_metadata.audio_offset:
            raise FLACTagCheckError("Encoded audio bytes changed.")
        digest = sha256()
        for offset in range(0, encoded_bytes, READ_SIZE):
            size = min(READ_SIZE, encoded_bytes - offset)
            data = read_exact(before, size)
            if data != read_exact(after, size):
                raise FLACTagCheckError("Encoded audio bytes changed.")
            digest.update(data)
        validate_audio(before)
        validate_audio(after)
        if file_state(before) != original_state or file_state(after) != edited_state:
            raise FLACTagCheckError("A file changed during verification.")
    return FLACTagCheck(original_metadata.audio_offset, edited_metadata.audio_offset,
                        encoded_bytes, digest.hexdigest(), fields)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("edited", type=Path)
    parser.add_argument("--allow-field", action="append", default=[], help="Vorbis comment field that may change.")
    args = parser.parse_args()
    try:
        result = verify_tag_update(args.original, args.edited, args.allow_field)
    except (FLACTagCheckError, OSError) as error:
        parser.exit(1, f"{error}\n")
    print(json.dumps(asdict(result), indent=2))


if __name__ == "__main__":
    main()
