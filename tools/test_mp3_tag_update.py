from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from check_mp3_tag_update import MP3TagCheckError, verify_tag_update


def syncsafe(value):
    return bytes((value >> shift) & 0x7F for shift in (21, 14, 7, 0))


def tag(text, version=3):
    payload = b"\x00" + text
    return id3(id3_frame(b"TIT2", payload, version=version), padding=9, version=version)


def id3_frame(kind, payload, *, version=4, flags=b"\0\0"):
    length = len(payload).to_bytes(4, "big") if version == 3 else syncsafe(len(payload))
    return kind + length + flags + payload


def id3(*frames, padding=0, version=4):
    body = b"".join(frames) + bytes(padding)
    return b"ID3" + bytes((version, 0, 0)) + syncsafe(len(body)) + body


def geob(name, payload, *, encoding=0, version=4, flags=b"\0\0", mime=b"application/octet-stream"):
    if encoding in (1, 2):
        codec = "utf-16" if encoding == 1 else "utf-16-be"
        fields = b"\0\0" + name.encode(codec) + b"\0\0"
    else:
        fields = b"\0" + name.encode("latin-1" if encoding == 0 else "utf-8") + b"\0"
    return id3_frame(b"GEOB", bytes([encoding]) + mime + b"\0" + fields + payload,
                     version=version, flags=flags)


FIRST_FRAME = bytes.fromhex("ff fb 90 64") + bytes(32) + b"Info" + bytes(377)
SECOND_FRAME = bytes.fromhex("ff fb a2 64") + bytes(519)
AUDIO = FIRST_FRAME + SECOND_FRAME
TRAILER = b"TAG" + bytes(125)


class MP3TagUpdateTests(unittest.TestCase):
    def verify(self, original, edited, allowed_geob=None):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            original_path = root / "original.mp3"
            edited_path = root / "edited.mp3"
            original_path.write_bytes(original)
            edited_path.write_bytes(edited)
            try:
                return verify_tag_update(original_path, edited_path, allowed_geob=allowed_geob)
            finally:
                self.assertEqual(original_path.read_bytes(), original)
                self.assertEqual(edited_path.read_bytes(), edited)

    def test_accepts_a_resized_leading_tag_with_identical_frames_and_trailer(self):
        original_tag = tag(b"Short title")
        edited_tag = tag(b"An updated title" * 12, version=4)
        result = self.verify(original_tag + AUDIO + TRAILER, edited_tag + AUDIO + TRAILER)
        self.assertEqual(result.original_tag_bytes, len(original_tag))
        self.assertEqual(result.edited_tag_bytes, len(edited_tag))
        self.assertEqual(result.encoded_bytes, len(AUDIO))
        self.assertEqual(result.frames, 2)
        self.assertEqual(result.encoded_sha256, sha256(AUDIO).hexdigest())

    def test_accepts_a_new_tag_with_untagged_audio(self):
        result = self.verify(AUDIO, tag(b"New tag") + AUDIO)
        self.assertEqual(result.original_tag_bytes, 0)
        self.assertEqual(result.encoded_bytes, len(AUDIO))

    def test_rejects_changes_to_encoded_bytes_and_the_gapless_frame(self):
        for index in (40, 420):
            with self.subTest(index=index):
                changed = bytearray(AUDIO)
                changed[index] ^= 1
                with self.assertRaisesRegex(MP3TagCheckError, "Bytes outside"):
                    self.verify(tag(b"Title") + AUDIO, tag(b"New title") + changed)

    def test_rejects_trailing_tag_changes(self):
        changed_trailer = b"TAG" + b"X" + bytes(124)
        with self.assertRaisesRegex(MP3TagCheckError, "Bytes outside"):
            self.verify(AUDIO + TRAILER, tag(b"New title") + AUDIO + changed_trailer)

    def test_verifies_samples_beyond_the_first_read(self):
        audio = FIRST_FRAME * 800
        result = self.verify(audio + TRAILER, tag(b"New title") + audio + TRAILER)
        self.assertEqual(result.encoded_sha256, sha256(audio).hexdigest())
        with self.assertRaisesRegex(MP3TagCheckError, "Bytes outside"):
            self.verify(audio, tag(b"New title") + audio[:-1] + b"X")

    def test_rejects_malformed_or_unsupported_inputs_even_when_identical(self):
        bad_size = b"ID3\x03\0\0\x80\0\0\0"
        overlong_frame = b"TIT2" + (600).to_bytes(4, "big") + b"\0\0short"
        bad_tag = b"ID3\x03\0\0" + syncsafe(len(overlong_frame)) + overlong_frame
        unsupported_id3 = b"ID3\x03\0\x40" + tag(b"Title")[6:]
        for bad_input in (bad_size + AUDIO, bad_tag + AUDIO, unsupported_id3 + AUDIO,
                          tag(b"Title"), AUDIO[:-1], AUDIO + b"unknown"):
            with self.subTest(prefix=bad_input[:14], count=len(bad_input)):
                with self.assertRaises(MP3TagCheckError):
                    self.verify(bad_input, bad_input)

    def test_tag_marker_inside_the_last_audio_frame_is_still_audio(self):
        data = AUDIO[:-128] + b"TAG" + AUDIO[-125:]
        result = self.verify(data, tag(b"Title") + data)
        self.assertEqual(result.encoded_bytes, len(AUDIO))
        self.assertEqual(result.encoded_sha256, sha256(data).hexdigest())

    def test_named_geob_comparison_checks_both_serato_marker_records(self):
        fields = ("Serato Markers2", "Serato Markers_")
        title = id3_frame(b"TIT2", b"\x00Title")
        gain = geob("Serato Autotags", b"stable")
        before = id3(title, geob(fields[0], b"old"), gain, geob(fields[1], b"old")) + AUDIO
        after = id3(title, geob(fields[0], b"longer cue"), gain, geob(fields[1], b"loop"), padding=27) + AUDIO
        result = self.verify(before, after, fields)
        self.assertEqual(result.changed_geob, fields)
        self.assertNotEqual(result.original_tag_bytes, result.edited_tag_bytes)
        self.assertEqual(result.encoded_sha256, sha256(AUDIO).hexdigest())
        with self.assertRaisesRegex(MP3TagCheckError, "Protected ID3 frames changed"):
            self.verify(before, after, (fields[0],))

    def test_named_geob_comparison_rejects_other_tags_and_version_changes(self):
        name = "Serato Markers2"
        original = id3(id3_frame(b"TIT2", b"\x00Title"), geob(name, b"old")) + AUDIO
        for edited in (
            id3(id3_frame(b"TIT2", b"\x00New title"), geob(name, b"new")),
            id3(geob(name, b"new")),
            id3(id3_frame(b"TIT2", b"\x00Title", version=3), geob(name, b"new", version=3), version=3),
        ):
            with self.subTest(edited=edited):
                with self.assertRaises(MP3TagCheckError):
                    self.verify(original, edited + AUDIO, (name,))

    def test_named_geob_comparison_handles_utf16_identity_and_add_remove(self):
        name = "Serato BeatGrid"
        before = id3(geob("Unrelated object", b"keep", encoding=2), version=4) + AUDIO
        after = id3(geob("Unrelated object", b"keep", encoding=2), geob(name, b"grid", encoding=1)) + AUDIO
        for original, edited in ((before, after), (after, before)):
            with self.subTest(original=original):
                self.assertEqual(self.verify(original, edited, (name,)).changed_geob, (name,))

    def test_named_geob_comparison_rejects_ambiguous_or_unsupported_identities(self):
        name = "Serato Markers2"
        item = geob(name, b"marker")
        for data in (
            id3(item, geob(name, b"duplicate", encoding=3)),
            id3(geob(name, b"changed", flags=b"\0\x02")),
            id3(geob(name, b"changed", mime=b"text/plain")),
            id3(id3_frame(b"GEOB", b"\0missing separators")),
        ):
            with self.subTest(data=data):
                with self.assertRaises(MP3TagCheckError):
                    self.verify(data + AUDIO, data + AUDIO, (name,))


if __name__ == "__main__":
    unittest.main()
