from hashlib import sha256
from pathlib import Path
from struct import pack
from tempfile import TemporaryDirectory
import unittest

from check_m4a_tag_update import M4ATagCheckError, verify_tag_update


SAMPLES = b"abCDEfghi"
FIELDS = ("tmpo", "----:org.generikdj.fixture:Grid")


def atom(kind, body, *, extended=False):
    if extended:
        return pack(">I4sQ", 1, kind, len(body) + 16) + body
    return pack(">I4s", len(body) + 8, kind) + body


def table(kind, values, row_format="I"):
    return atom(kind, pack(">II", 0, len(values)) + b"".join(
        pack(">" + row_format, *row) for row in values
    ))


def tag(kind, value):
    return atom(kind, atom(b"data", pack(">II", 1, 0) + value))


def freeform(owner, name, value):
    return atom(b"----", atom(b"mean", bytes(4) + owner) + atom(b"name", bytes(4) + name)
                + atom(b"data", pack(">II", 1, 0) + value))


def m4a(*, tags=(), padding=0, audio=SAMPLES, relative=(0, 5), wide_offsets=False,
        media_first=False, extended_media=False, codec=b"mp4a", cookie=b"config",
        chunk_map=((1, 2, 1), (2, 1, 1)), sizes=(2, 3, 4), timing=1024,
        fixed_size=0, ref_flags=1, extra_movie=b"", extra_file=b"", metadata_handler=b"mdir"):
    ftyp = atom(b"ftyp", b"M4A \x00\x00\x00\x00M4A ")
    free = atom(b"free", bytes(padding))
    media = atom(b"mdat", audio, extended=extended_media)

    def movie(offsets):
        sample_entry = atom(codec, bytes(6) + pack(">H", 1) + bytes(20) + atom(b"esds", cookie))
        stsd = atom(b"stsd", pack(">II", 0, 1) + sample_entry)
        offsets = table(b"co64" if wide_offsets else b"stco", [(offset,) for offset in offsets],
                        "Q" if wide_offsets else "I")
        sample_sizes = b"" if fixed_size else pack(">" + "I" * len(sizes), *sizes)
        stsz = atom(b"stsz", pack(">III", 0, fixed_size, len(sizes)) + sample_sizes)
        stbl = atom(b"stbl", stsd + offsets + table(b"stsc", chunk_map, "III") + stsz
                    + table(b"stts", [(len(sizes), timing)], "II"))
        dref = atom(b"dref", pack(">II", 0, 1) + atom(b"url ", pack(">I", ref_flags)))
        hdlr = atom(b"hdlr", bytes(8) + b"soun" + bytes(12))
        trak = atom(b"trak", atom(b"mdia", hdlr + atom(b"minf", atom(b"dinf", dref) + stbl)))
        tags_box = atom(b"ilst", tag(b"\xa9nam", b"Original") + b"".join(tags))
        meta_hdlr = atom(b"hdlr", bytes(8) + metadata_handler + bytes(12))
        return atom(b"moov", trak + extra_movie + atom(b"udta", atom(b"meta", bytes(4) + meta_hdlr + tags_box)))

    audio_start = len(ftyp) + len(free) + (16 if extended_media else 8)
    if not media_first:
        audio_start += len(movie(relative))
    moov = movie(tuple(audio_start + offset for offset in relative))
    return ftyp + free + (media + moov if media_first else moov + media) + extra_file


class M4ATagUpdateTests(unittest.TestCase):
    def verify(self, original, edited, fields=FIELDS):
        with TemporaryDirectory() as directory:
            before = Path(directory) / "original.m4a"
            after = Path(directory) / "edited.m4a"
            before.write_bytes(original)
            after.write_bytes(edited)
            try:
                return verify_tag_update(before, after, fields)
            finally:
                self.assertEqual(before.read_bytes(), original)
                self.assertEqual(after.read_bytes(), edited)

    def test_accepts_named_fields_and_relocated_audio(self):
        before = m4a(tags=(tag(b"tmpo", b"96"),))
        after = m4a(tags=(tag(b"tmpo", b"124"), freeform(b"org.generikdj.fixture", b"Grid", b"1234")),
                    padding=23, media_first=True, extended_media=True)
        result = self.verify(before, after)
        self.assertEqual(result.changed_fields, tuple(sorted(FIELDS)))
        self.assertNotEqual(result.original_audio_offset, result.edited_audio_offset)
        self.assertEqual(result.encoded_bytes, len(SAMPLES))
        self.assertEqual(result.encoded_sha256, sha256(SAMPLES).hexdigest())
        self.assertEqual(result.sample_count, 3)
        self.assertEqual(self.verify(after, before).changed_fields, tuple(sorted(FIELDS)))

    def test_accepts_a_wider_offset_table_for_the_same_samples(self):
        before = m4a(codec=b"alac")
        after = m4a(codec=b"alac", wide_offsets=True)
        self.assertEqual(self.verify(before, after).codec, "alac")

    def test_checks_fixed_sample_sizes(self):
        before = m4a(sizes=(3, 3, 3), fixed_size=3, relative=(0, 6))
        after = m4a(sizes=(3, 3, 3), fixed_size=3, relative=(0, 6), padding=5)
        self.assertEqual(self.verify(before, after).sample_count, 3)
        with self.assertRaisesRegex(M4ATagCheckError, "lies outside the media data"):
            self.verify(before, m4a(sizes=(4, 4, 4), fixed_size=4, relative=(0, 8)))

    def test_rejects_changed_encoded_bytes(self):
        with self.assertRaisesRegex(M4ATagCheckError, "Encoded audio bytes changed"):
            self.verify(m4a(), m4a(audio=SAMPLES[:-1] + b"X"))

    def test_rejects_unchanged_media_with_a_different_sample_map(self):
        before = m4a(audio=SAMPLES + b"ABCD")
        for change in ({"relative": (0, 9)}, {"sizes": (3, 2, 4)}, {"timing": 2048}, {"cookie": b"other"}):
            with self.subTest(change=change):
                with self.assertRaises(M4ATagCheckError):
                    self.verify(before, m4a(audio=SAMPLES + b"ABCD", **change))

    def test_rejects_fields_outside_the_allowlist(self):
        changed = m4a(tags=(tag(b"\xa9ART", b"Other"),))
        with self.assertRaisesRegex(M4ATagCheckError, "Unapproved metadata"):
            self.verify(m4a(), changed)

    def test_rejects_changes_to_protected_playback_tags(self):
        for field, item in (
            ("pgap", tag(b"pgap", b"1")),
            ("----:com.apple.iTunes:iTunSMPB", freeform(b"com.apple.iTunes", b"iTunSMPB", b"change")),
            ("----:com.apple.iTunes:iTunNORM", freeform(b"com.apple.iTunes", b"iTunNORM", b"change")),
        ):
            with self.subTest(field=field):
                with self.assertRaisesRegex(M4ATagCheckError, "protected playback field"):
                    self.verify(m4a(), m4a(tags=(item,)), (field,))

    def test_rejects_malformed_or_unsupported_layouts_even_if_unchanged(self):
        for item in (
            m4a()[:-1], m4a(relative=(0, 12)), m4a(relative=(0, 3)), m4a(ref_flags=0),
            m4a(chunk_map=((2, 2, 1),)), m4a(chunk_map=((1, 2, 2),)), m4a(sizes=(1, 1)),
            m4a(extra_movie=atom(b"trak", b"")), m4a(extra_file=atom(b"moof", b"")),
            m4a(metadata_handler=b"mdta"), m4a(tags=(tag(b"tmpo", b"1"), tag(b"tmpo", b"2"))),
        ):
            with self.subTest(item=item):
                with self.assertRaises(M4ATagCheckError):
                    self.verify(item, item)


if __name__ == "__main__":
    unittest.main()
