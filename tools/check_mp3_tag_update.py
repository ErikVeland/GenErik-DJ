"""Verify a leading ID3v2 tag edit on disposable MP3 copies."""

import argparse
from dataclasses import asdict, dataclass
from hashlib import sha256
import json
from os import fstat
from pathlib import Path
from stat import S_ISREG
from typing import BinaryIO


MPEG1_BITRATES = (0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320)
MPEG2_BITRATES = (0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160)
SAMPLE_RATES = (44_100, 48_000, 32_000)
SAMPLE_RATE_DIVISORS = (4, 0, 2, 1)
READ_SIZE = 256 * 1024


class MP3TagCheckError(ValueError):
    """The tool could not verify a tag-only edit."""


@dataclass(frozen=True)
class MP3TagCheck:
    original_tag_bytes: int
    edited_tag_bytes: int
    encoded_bytes: int
    frames: int
    encoded_sha256: str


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


def leading_tag_end(file: BinaryIO, size: int) -> int:
    header = file.read(10)
    if not header.startswith(b"ID3"):
        return 0
    if len(header) != 10 or header[3] not in (3, 4) or header[4:6] != b"\x00\x00":
        raise MP3TagCheckError("The ID3 tag version or flags are unsupported.")
    end = 10 + syncsafe_integer(header[6:])
    if end > size - 4:
        raise MP3TagCheckError("The leading ID3 tag extends beyond the audio boundary.")
    while file.tell() < end:
        remaining = end - file.tell()
        frame = read_exact(file, min(10, remaining))
        if frame[0] == 0:
            if any(frame):
                raise MP3TagCheckError("The ID3 tag contains invalid padding.")
            while file.tell() < end:
                if any(read_exact(file, min(READ_SIZE, end - file.tell()))):
                    raise MP3TagCheckError("The ID3 tag contains invalid padding.")
            return end
        if len(frame) < 10 or not all(byte in b"ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789" for byte in frame[:4]):
            raise MP3TagCheckError("The ID3 tag contains an invalid frame header.")
        length = int.from_bytes(frame[4:8], "big") if header[3] == 3 else syncsafe_integer(frame[4:8])
        if not 0 < length <= end - file.tell():
            raise MP3TagCheckError("The ID3 frame extends beyond the tag.")
        file.seek(length, 1)
    return end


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


def verify_tag_update(original: Path, edited: Path) -> MP3TagCheck:
    """Compare all bytes after the leading ID3v2 tag without modifying either file."""
    if not original.is_file() or not edited.is_file():
        raise MP3TagCheckError("Use two regular MP3 files.")
    with original.open("rb") as before, edited.open("rb") as after:
        before_state, after_state = file_state(before), file_state(after)
        original_tag = leading_tag_end(before, before_state[0])
        edited_tag = leading_tag_end(after, after_state[0])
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
    return MP3TagCheck(original_tag, edited_tag, encoded_bytes, frames, digest.hexdigest())


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("edited", type=Path)
    arguments = parser.parse_args()
    try:
        result = verify_tag_update(arguments.original, arguments.edited)
    except (MP3TagCheckError, OSError) as error:
        parser.exit(1, f"{error}\n")
    print(json.dumps(asdict(result), indent=2))


if __name__ == "__main__":
    main()
