from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from check_mp3_tag_update import MP3TagCheckError, verify_tag_update


def syncsafe(value):
    return bytes((value >> shift) & 0x7F for shift in (21, 14, 7, 0))


def tag(text, version=3):
    payload = b"\x00" + text
    length = len(payload).to_bytes(4, "big") if version == 3 else syncsafe(len(payload))
    body = b"TIT2" + length + b"\0\0" + payload + bytes(9)
    return b"ID3" + bytes((version, 0, 0)) + syncsafe(len(body)) + body


FIRST_FRAME = bytes.fromhex("ff fb 90 64") + bytes(32) + b"Info" + bytes(377)
SECOND_FRAME = bytes.fromhex("ff fb a2 64") + bytes(519)
AUDIO = FIRST_FRAME + SECOND_FRAME
TRAILER = b"TAG" + bytes(125)


class MP3TagUpdateTests(unittest.TestCase):
    def verify(self, original, edited):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            original_path = root / "original.mp3"
            edited_path = root / "edited.mp3"
            original_path.write_bytes(original)
            edited_path.write_bytes(edited)
            result = verify_tag_update(original_path, edited_path)
            self.assertEqual(original_path.read_bytes(), original)
            self.assertEqual(edited_path.read_bytes(), edited)
            return result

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


if __name__ == "__main__":
    unittest.main()
