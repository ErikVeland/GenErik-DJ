from hashlib import sha256
from pathlib import Path
from shutil import which
from tempfile import TemporaryDirectory
import unittest

from check_flac_tag_update import FLACTagCheckError, verify_tag_update


STREAMINFO = bytes.fromhex("100010000000000000000ac442f000000200" + "00" * 16)
SILENCE = bytes.fromhex("fff8991800e60000000000009aaa")


def comment(*fields, vendor=b"Test encoder"):
    def string(value):
        return len(value).to_bytes(4, "little") + value

    return string(vendor) + len(fields).to_bytes(4, "little") + b"".join(map(string, fields))


def flac(blocks, *, streaminfo=STREAMINFO, audio=SILENCE):
    blocks = [(0, streaminfo), *blocks]
    metadata = b"".join(
        bytes((kind | (0x80 if index == len(blocks) - 1 else 0),))
        + len(payload).to_bytes(3, "big") + payload
        for index, (kind, payload) in enumerate(blocks)
    )
    return b"fLaC" + metadata + audio


class FLACTagUpdateTests(unittest.TestCase):
    def verify(self, original, edited, fields=("BPM",)):
        with TemporaryDirectory() as directory:
            before = Path(directory) / "original.flac"
            after = Path(directory) / "edited.flac"
            before.write_bytes(original)
            after.write_bytes(edited)
            try:
                return verify_tag_update(before, after, fields)
            finally:
                self.assertEqual(before.read_bytes(), original)
                self.assertEqual(after.read_bytes(), edited)

    @unittest.skipUnless(which("flac"), "The FLAC validator is unavailable.")
    def test_accepts_a_resized_comment_block_and_padding(self):
        original = flac([(4, comment(b"bpm=96", b"ARTIST=Test Artist")), (1, bytes(30))])
        edited = flac([(4, comment(b"BPM=126.5", b"ARTIST=Test Artist")), (1, bytes(10))])
        result = self.verify(original, edited)
        self.assertNotEqual(result.original_audio_offset, result.edited_audio_offset)
        self.assertEqual(result.changed_fields, ("BPM",))
        self.assertEqual(result.encoded_bytes, len(SILENCE))
        self.assertEqual(result.encoded_sha256, sha256(SILENCE).hexdigest())

    @unittest.skipUnless(which("flac"), "The FLAC validator is unavailable.")
    def test_accepts_adding_and_clearing_an_allowed_field(self):
        before = flac([])
        after = flac([(4, comment(b"BPM=126"))])
        self.assertEqual(self.verify(before, after).changed_fields, ("BPM",))
        self.assertEqual(self.verify(after, before).changed_fields, ("BPM",))

    def test_rejects_changes_to_other_fields_and_metadata_blocks(self):
        before = flac([(4, comment(b"BPM=96", b"TITLE=Original")), (2, b"TESTone")])
        for after in (
            flac([(4, comment(b"BPM=126", b"TITLE=Other")), (2, b"TESTone")]),
            flac([(4, comment(b"BPM=126", b"TITLE=Original", vendor=b"Other encoder")), (2, b"TESTone")]),
            flac([(4, comment(b"BPM=126", b"TITLE=Original")), (2, b"TESTtwo")]),
            flac([(4, comment(b"BPM=96", b"TITLE=Original")), (2, b"TESTone")],
                 streaminfo=STREAMINFO[:-1] + b"\x01"),
        ):
            with self.subTest(after=after):
                with self.assertRaises(FLACTagCheckError):
                    self.verify(before, after)

    def test_never_permits_a_channel_layout_change(self):
        before = flac([(4, comment(b"WAVEFORMATEXTENSIBLE_CHANNEL_MASK=0x3"))])
        after = flac([(4, comment(b"WAVEFORMATEXTENSIBLE_CHANNEL_MASK=0"))])
        with self.assertRaisesRegex(FLACTagCheckError, "channel layout"):
            self.verify(before, after, ("waveformatextensible_channel_mask",))

    def test_rejects_a_changed_frame_or_trailing_bytes(self):
        before = flac([(4, comment(b"BPM=96"))])
        for audio in (SILENCE[:-1] + b"\x00", SILENCE + b"trailer", SILENCE[:-1]):
            with self.subTest(audio=audio):
                with self.assertRaisesRegex(FLACTagCheckError, "Encoded audio bytes changed"):
                    self.verify(before, flac([(4, comment(b"BPM=126"))], audio=audio))

    def test_rejects_malformed_or_unsupported_metadata(self):
        for data in (
            b"OggS" + flac([]),
            flac([(1, b"\x01")]),
            flac([(4, comment(b"MISSING_EQUALS"))]),
            flac([(4, comment(b"BPM=\xff"))]),
            flac([(4, comment()), (4, comment())]),
            flac([(0, STREAMINFO)]),
            flac([(127, b"reserved")]),
            flac([(4, comment())])[:45],
        ):
            with self.subTest(data=data):
                with self.assertRaises(FLACTagCheckError):
                    self.verify(data, data)

    @unittest.skipUnless(which("flac"), "The FLAC validator is unavailable.")
    def test_rejects_a_corrupt_audio_frame_even_when_both_copies_match(self):
        invalid = flac([], audio=SILENCE[:-1] + b"\x00")
        with self.assertRaisesRegex(FLACTagCheckError, "cannot validate the encoded audio"):
            self.verify(invalid, invalid)


if __name__ == "__main__":
    unittest.main()
