#!/usr/bin/env python3
"""Check that named M4A tag edits preserve the encoded audio and sample map."""
import argparse
from array import array
from collections.abc import Iterable
from dataclasses import asdict, dataclass
from hashlib import sha256
from io import BytesIO
import json
import os
from pathlib import Path
from struct import calcsize, iter_unpack, unpack


READ_SIZE = 1024 * 1024
MAX_MOVIE_SIZE = 32 * READ_SIZE
PADDING = {b"free", b"skip", b"wide"}
LOCAL_DATA_REFERENCE = bytes.fromhex("00000000 00000001 0000000c 75726c20 00000001")
PROTECTED_TAGS = {"pgap", "rgad", "r128", "replaygain"}
PROTECTED_PREFIXES = ("itun", "replaygain_", "r128_")


class M4ATagCheckError(ValueError):
    """The files do not prove a tag-only edit."""


@dataclass(frozen=True)
class Atom:
    kind: bytes
    start: int
    body: int
    end: int


@dataclass(frozen=True)
class Movie:
    structure: tuple
    tags: dict[str, bytes]
    codec: str
    sample_count: int
    media: Atom


@dataclass(frozen=True)
class M4ATagCheck:
    codec: str
    sample_count: int
    original_audio_offset: int
    edited_audio_offset: int
    encoded_bytes: int
    encoded_sha256: str
    changed_fields: tuple[str, ...]


def read_at(stream, start, size):
    stream.seek(start)
    data = stream.read(size)
    if len(data) != size:
        raise M4ATagCheckError("The file ends inside an atom.")
    return data


def atoms(stream, start, end, *, top_level=False):
    while start < end:
        if end - start < 8:
            raise M4ATagCheckError("An atom header is incomplete.")
        size, kind = unpack(">I4s", read_at(stream, start, 8))
        header = 8
        if size == 1 and end - start >= 16:
            size, = unpack(">Q", read_at(stream, start + 8, 8))
            header = 16
        elif size == 0 and top_level:
            size = end - start
        if size < header or size > end - start:
            raise M4ATagCheckError("An atom extends outside its container.")
        yield Atom(kind, start, start + header, start + size)
        start += size


def only(boxes, *kinds):
    matches = [box for box in boxes if box.kind in kinds]
    if len(matches) != 1:
        names = " or ".join(kind.decode("ascii") for kind in kinds)
        raise M4ATagCheckError(f"Expected one {names} atom.")
    return matches[0]


def payload(stream, box):
    return read_at(stream, box.body, box.end - box.body)


def raw_atom(data, box):
    return data[box.start:box.end]


def handler(data, boxes):
    box = only(boxes, b"hdlr")
    if box.end - box.body < 24 or data[box.body:box.body + 4] != bytes(4):
        raise M4ATagCheckError("The media or metadata handler has an unsupported layout.")
    return data[box.body + 8:box.body + 12]


def full_box_rows(data, box, row_format):
    if box.end - box.body < 8:
        raise M4ATagCheckError("A sample table header is incomplete.")
    flags, count = unpack(">II", data[box.body:box.body + 8])
    rows = memoryview(data)[box.body + 8:box.end]
    if flags or not count or len(rows) != count * calcsize(row_format):
        raise M4ATagCheckError("A sample table has an invalid size or version.")
    return iter_unpack(row_format, rows), count


def sample_sizes(data, box):
    if box.end - box.body < 12:
        raise M4ATagCheckError("The sample size table header is incomplete.")
    flags, fixed_size, sample_count = unpack(">III", data[box.body:box.body + 12])
    sizes = memoryview(data)[box.body + 12:box.end]
    if flags or not sample_count or len(sizes) != (0 if fixed_size else sample_count * 4):
        raise M4ATagCheckError("The sample size table has an invalid size or version.")
    return fixed_size, sample_count, iter_unpack(">I", sizes)


def relative_offsets(data, boxes, offsets, media):
    offset_rows, chunk_count = full_box_rows(data, offsets, ">I" if offsets.kind == b"stco" else ">Q")
    map_rows, _ = full_box_rows(data, only(boxes, b"stsc"), ">III")
    fixed_size, sample_count, size_rows = sample_sizes(data, only(boxes, b"stsz"))
    media_size = media.end - media.body
    chunks = array("Q")
    first, previous_end, consumed = 1, 0, 0
    entry = next(map_rows)
    while entry is not None:
        start, per_chunk, description = entry
        entry = next(map_rows, None)
        end = entry[0] if entry is not None else chunk_count + 1
        if start != first or not start < end <= chunk_count + 1 or not per_chunk or description != 1:
            raise M4ATagCheckError("The sample-to-chunk table has an invalid entry.")
        consumed += (end - start) * per_chunk
        if consumed > sample_count:
            raise M4ATagCheckError("The chunks contain more samples than the size table.")
        for _ in range(start, end):
            chunk_size = per_chunk * fixed_size
            if not fixed_size:
                for _ in range(per_chunk):
                    size, = next(size_rows)
                    if not size:
                        raise M4ATagCheckError("The sample size table contains an empty sample.")
                    chunk_size += size
            absolute, = next(offset_rows)
            offset = absolute - media.body
            if offset < previous_end or offset + chunk_size > media_size:
                raise M4ATagCheckError("A chunk overlaps another chunk or lies outside the media data.")
            chunks.append(offset)
            previous_end = offset + chunk_size
        first = end
    if consumed != sample_count:
        raise M4ATagCheckError("The chunk map omits samples from the size table.")
    return chunks, sample_count


def read_tags(stream, data, ilst):
    def text_field(items, kind):
        value = payload(stream, only(items, kind))
        if len(value) <= 4 or value[:4] != bytes(4) or b"\0" in value[4:]:
            raise M4ATagCheckError("A custom metadata field has an invalid name.")
        try:
            return value[4:].decode("utf-8")
        except UnicodeDecodeError as error:
            raise M4ATagCheckError("A custom metadata field name is not UTF-8.") from error

    tags = {}
    for item in atoms(stream, ilst.body, ilst.end):
        parts = list(atoms(stream, item.body, item.end))
        values = [part for part in parts if part.kind == b"data"]
        if not values or any(part.end - part.body < 8 for part in values):
            raise M4ATagCheckError("A metadata field has an invalid value header.")
        if item.kind == b"----":
            owner, name = text_field(parts, b"mean"), text_field(parts, b"name")
            if ":" in owner or len(parts) != len(values) + 2:
                raise M4ATagCheckError("A custom metadata field has an invalid layout.")
            field = f"----:{owner}:{name}"
        else:
            if len(parts) != len(values):
                raise M4ATagCheckError("A metadata field has an unsupported layout.")
            field = item.kind.decode("latin-1")
        if field in tags:
            raise M4ATagCheckError("The metadata has duplicate field names.")
        tags[field] = raw_atom(data, item)
    return tags


def read_movie(stream, size, allowed):
    top = list(atoms(stream, 0, size, top_level=True))
    ftyp, movie, media = (only(top, kind) for kind in (b"ftyp", b"moov", b"mdat"))
    if top[0] != ftyp or ftyp.end - ftyp.body not in range(8, 4097, 4):
        raise M4ATagCheckError("The M4A file type atom has an unsupported layout.")
    for box in top:
        if box in (ftyp, movie, media):
            continue
        if box.kind not in PADDING or (box.kind == b"wide" and box.end != box.body):
            raise M4ATagCheckError("The M4A file has an unsupported top-level atom.")
        for start in range(box.body, box.end, READ_SIZE):
            if any(read_at(stream, start, min(READ_SIZE, box.end - start))):
                raise M4ATagCheckError("The M4A file has non-zero padding.")
    if movie.end - movie.body > MAX_MOVIE_SIZE:
        raise M4ATagCheckError("The M4A movie metadata exceeds the checker's size limit.")
    data = payload(stream, movie)
    metadata = BytesIO(data)
    containers = {}

    def descend(boxes, kind, prefix=b""):
        box = only(boxes, kind)
        if data[box.body:box.body + len(prefix)] != prefix:
            raise M4ATagCheckError("The metadata atom version is unsupported.")
        children = list(atoms(metadata, box.body + len(prefix), box.end))
        containers[box.start] = (prefix, children)
        return children

    root = list(atoms(metadata, 0, len(data)))
    if any(box.kind in (b"mvex", b"cmov") for box in root):
        raise M4ATagCheckError("Fragmented or compressed movies are unsupported.")
    mdia = descend(descend(root, b"trak"), b"mdia")
    if handler(data, mdia) != b"soun":
        raise M4ATagCheckError("Expected a single audio track.")
    minf = descend(mdia, b"minf")
    dref = only(descend(minf, b"dinf"), b"dref")
    if payload(metadata, dref) != LOCAL_DATA_REFERENCE:
        raise M4ATagCheckError("Expected one self-contained audio data reference.")
    stbl = descend(minf, b"stbl")
    stsd = only(stbl, b"stsd")
    if data[stsd.body:stsd.body + 8] != bytes.fromhex("00000000 00000001"):
        raise M4ATagCheckError("Expected one audio sample description.")
    entries = list(atoms(metadata, stsd.body + 8, stsd.end))
    entry = only(entries, b"mp4a", b"alac")
    if len(entries) != 1 or entry.end - entry.body < 28 or data[entry.body + 6:entry.body + 8] != b"\0\1":
        raise M4ATagCheckError("Expected one local AAC or ALAC sample description.")
    if any(box.kind == b"stz2" for box in stbl):
        raise M4ATagCheckError("Compact sample sizes are unsupported.")
    offset_box = only(stbl, b"stco", b"co64")
    offsets, sample_count = relative_offsets(data, stbl, offset_box, media)
    meta = descend(descend(root, b"udta"), b"meta", bytes(4))
    if handler(data, meta) != b"mdir":
        raise M4ATagCheckError("Expected iTunes-style metadata.")
    ilst = only(meta, b"ilst")
    tags = read_tags(metadata, data, ilst)
    protected_tags = tuple((name, raw) for name, raw in tags.items() if name not in allowed)

    def signature(box):
        if box == offset_box:
            return ("chunk offsets", offsets)
        if box == ilst:
            return ("metadata items", protected_tags)
        if box.start in containers:
            prefix, children = containers[box.start]
            return (box.kind, prefix, tuple(map(signature, children)))
        return raw_atom(data, box)

    structure = (read_at(stream, ftyp.start, ftyp.end - ftyp.start), tuple(map(signature, root)))
    return Movie(structure, tags, entry.kind.decode("ascii"), sample_count, media)


def file_state(stream):
    state = os.fstat(stream.fileno())
    return state.st_size, state.st_mtime_ns, state.st_ctime_ns


def verify_tag_update(original: Path, edited: Path, allowed_fields: Iterable[str] = ()) -> M4ATagCheck:
    allowed = set(allowed_fields)
    for field in allowed:
        custom = field.split(":", 2)
        if field.startswith("----:"):
            if len(custom) != 3 or not all(custom):
                raise M4ATagCheckError("Use ----:namespace:name for a custom metadata field.")
            name = custom[2].casefold()
        elif len(field) == 4 and field != "----" and all(31 < ord(char) <= 255 for char in field):
            name = field.casefold()
        else:
            raise M4ATagCheckError("Use four characters for a standard metadata field.")
        if name in PROTECTED_TAGS or name.startswith(PROTECTED_PREFIXES):
            raise M4ATagCheckError(f"{field} is a protected playback field.")
    if not original.is_file() or not edited.is_file():
        raise M4ATagCheckError("Use two regular M4A files.")
    with original.open("rb") as before, edited.open("rb") as after:
        before_state, after_state = file_state(before), file_state(after)
        previous = read_movie(before, before_state[0], allowed)
        current = read_movie(after, after_state[0], allowed)
        changed = {name for name in previous.tags.keys() | current.tags.keys()
                   if previous.tags.get(name) != current.tags.get(name)}
        if changed - allowed:
            raise M4ATagCheckError("Unapproved metadata fields changed.")
        if previous.structure != current.structure:
            raise M4ATagCheckError("The protected M4A structure or sample map changed.")
        length = previous.media.end - previous.media.body
        if length != current.media.end - current.media.body:
            raise M4ATagCheckError("Encoded audio bytes changed.")
        digest = sha256()
        for offset in range(0, length, READ_SIZE):
            size = min(READ_SIZE, length - offset)
            chunk = read_at(before, previous.media.body + offset, size)
            if chunk != read_at(after, current.media.body + offset, size):
                raise M4ATagCheckError("Encoded audio bytes changed.")
            digest.update(chunk)
        if file_state(before) != before_state or file_state(after) != after_state:
            raise M4ATagCheckError("A file changed during verification.")
    return M4ATagCheck(previous.codec, previous.sample_count, previous.media.body, current.media.body,
                       length, digest.hexdigest(), tuple(sorted(changed)))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("edited", type=Path)
    parser.add_argument("--allow-field", action="append", default=[],
                        help="Metadata field that may change. Use --allow-field=----:namespace:name for a custom field.")
    args = parser.parse_args()
    try:
        result = verify_tag_update(args.original, args.edited, args.allow_field)
    except (M4ATagCheckError, OSError) as error:
        parser.exit(1, f"{error}\n")
    print(json.dumps(asdict(result), indent=2))


if __name__ == "__main__":
    main()
