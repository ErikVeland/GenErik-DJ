from base64 import b64encode
from contextlib import closing
from hashlib import sha256
from pathlib import Path
import sqlite3
from tempfile import TemporaryDirectory
import unittest

import prepare_serato_loop_probe as probe
from check_mp3_tag_update import MP3TagCheckError
from prepare_serato_loop_probe import LEGACY_MARKERS, MARKERS2, decode_markers2, edit_saved_loop
from serato_loop_readback import SeratoLoopReadbackError, verify_loop_readback
from test_mp3_tag_update import AUDIO, TRAILER, geob, id3, id3_frame
from test_prepare_serato_loop_probe import LEGACY, MODERN


PORTABLE_ID = "Music/Probe.mp3"
EDIT = {"slot": 0, "start_ms": 19701, "end_ms": 24020, "locked": True, "name": "Écho repeat"}


def capture(root, name, modern, legacy, audio=AUDIO):
    folder = root / name
    track = folder / PORTABLE_ID
    track.parent.mkdir(parents=True)
    track.write_bytes(id3(id3_frame(b"TIT2", b"\x00Fixture"), geob(MARKERS2, modern),
                          geob(LEGACY_MARKERS, legacy)) + audio)
    for database, row_id in (("root.sqlite", 13), ("master.sqlite", 407)):
        with closing(sqlite3.connect(folder / database)) as connection, connection:
            connection.execute("CREATE TABLE asset (id INTEGER PRIMARY KEY, portable_id TEXT)")
            connection.execute("INSERT INTO asset VALUES (?, ?)", (row_id, PORTABLE_ID))
    return folder


class SeratoLoopReadbackTests(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.before = capture(self.root, "before", MODERN, LEGACY)
        self.expected = edit_saved_loop(MODERN, LEGACY, **EDIT)

    def test_keeps_both_database_ids_and_the_exact_loop_and_audio(self):
        modern, legacy = self.expected
        # Rewrapping the modern payload and adding padding changes the tag bytes only.
        rewrapped = b"\x01\x01" + b64encode(decode_markers2(modern)) + b"\0" * 64
        after = capture(self.root, "after", rewrapped, legacy)
        inputs = {file: file.read_bytes() for folder in (self.before, after) for file in folder.rglob("*") if file.is_file()}
        result = verify_loop_readback(self.before, after, PORTABLE_ID, "5.2.0", **EDIT)
        self.assertEqual(result["row_ids"], {"root.sqlite": 13, "master.sqlite": 407})
        self.assertEqual(result["audio"]["encoded_sha256"], sha256(AUDIO).hexdigest())
        self.assertEqual(result["reported_serato_version"], "5.2.0")
        self.assertTrue(result["matches_expected"])
        self.assertNotIn(PORTABLE_ID, str(result))
        self.assertEqual({file: file.read_bytes() for file in inputs}, inputs)

    def test_staged_copy_passes_the_same_track_readback(self):
        after = capture(self.root, "staged", MODERN, LEGACY)
        track = after / PORTABLE_ID
        track.unlink()
        original = self.before / PORTABLE_ID
        before_bytes = original.read_bytes()
        receipt = probe.stage_loop_mp3(original, track, **EDIT)
        result = verify_loop_readback(self.before, after, PORTABLE_ID, "5.2.0", **EDIT)
        self.assertTrue(result["matches_expected"])
        self.assertEqual(receipt.encoded_sha256, result["audio"]["encoded_sha256"])
        self.assertEqual(original.read_bytes(), before_bytes)

    def test_stage_preserves_both_id3_versions_and_grows_a_tag_for_a_long_name(self):
        for version, encoding in ((3, 1), (4, 3)):
            with self.subTest(version=version):
                original = self.root / f"original-{version}.mp3"
                output = self.root / f"staged-{version}.mp3"
                protected = id3_frame(b"TIT2", b"\0Fixture", version=version)
                initial_tag = id3(geob(LEGACY_MARKERS, LEGACY, encoding=encoding, version=version),
                                  protected, geob(MARKERS2, MODERN, encoding=encoding, version=version),
                                  padding=16, version=version)
                original.write_bytes(initial_tag + AUDIO + TRAILER)
                receipt = probe.stage_loop_mp3(original, output, **{**EDIT, "name": "Écho" * 220})
                actual = output.read_bytes()
                self.assertEqual(actual[3], version)
                self.assertGreater(receipt.edited_tag_bytes, receipt.original_tag_bytes)
                self.assertEqual(actual[receipt.edited_tag_bytes:], AUDIO + TRAILER)
                self.assertIn(protected, actual[:receipt.edited_tag_bytes])
                self.assertEqual(original.read_bytes(), initial_tag + AUDIO + TRAILER)

    def test_stage_refuses_existing_output_and_leaves_no_file_when_audio_is_invalid(self):
        original = self.before / PORTABLE_ID
        before_bytes = original.read_bytes()
        output = self.root / "existing.mp3"
        output.write_bytes(b"existing copy")
        for path in (original, output):
            with self.subTest(path=path.name), self.assertRaises(FileExistsError):
                probe.stage_loop_mp3(original, path, **EDIT)
        self.assertEqual(original.read_bytes(), before_bytes)
        self.assertEqual(output.read_bytes(), b"existing copy")

        invalid = self.root / "invalid.mp3"
        invalid.write_bytes(before_bytes[:-1])
        output = self.root / "unpublished.mp3"
        with self.assertRaises(MP3TagCheckError):
            probe.stage_loop_mp3(invalid, output, **EDIT)
        self.assertFalse(output.exists())

    def test_rejects_an_edit_missing_from_either_mirrored_tag(self):
        modern, legacy = self.expected
        for index, pair in enumerate(((MODERN, legacy), (modern, LEGACY), (MODERN, LEGACY))):
            after = capture(self.root, f"after-{index}", *pair)
            with self.subTest(index=index), self.assertRaisesRegex(SeratoLoopReadbackError, "markers"):
                verify_loop_readback(self.before, after, PORTABLE_ID, "5.2.0", **EDIT)

    def test_rejects_a_change_to_another_loop_or_a_single_encoded_byte(self):
        other = edit_saved_loop(*self.expected, slot=1, start_ms=211, end_ms=1367)
        after = capture(self.root, "after", *other)
        with self.assertRaisesRegex(SeratoLoopReadbackError, "markers"):
            verify_loop_readback(self.before, after, PORTABLE_ID, "5.2.0", **EDIT)
        audio = AUDIO[:60] + bytes((AUDIO[60] ^ 1,)) + AUDIO[61:]
        altered = capture(self.root, "altered", *self.expected, audio=audio)
        with self.assertRaisesRegex(SeratoLoopReadbackError, "outside the leading ID3 tag"):
            verify_loop_readback(self.before, altered, PORTABLE_ID, "5.2.0", **EDIT)

    def test_rejects_a_replacement_or_duplicate_at_the_same_path(self):
        after = capture(self.root, "after", *self.expected)
        for database in ("root.sqlite", "master.sqlite"):
            path = after / database
            with closing(sqlite3.connect(path)) as connection, connection:
                connection.execute("UPDATE asset SET id = id + 1")
            with self.subTest(database=database), self.assertRaisesRegex(SeratoLoopReadbackError, "record ID changed"):
                verify_loop_readback(self.before, after, PORTABLE_ID, "5.2.0", **EDIT)
            with closing(sqlite3.connect(path)) as connection, connection:
                connection.execute("UPDATE asset SET id = id - 1")
        with closing(sqlite3.connect(after / "root.sqlite")) as connection, connection:
            connection.execute("INSERT INTO asset VALUES (88, ?)", (PORTABLE_ID.lower(),))
        with self.assertRaisesRegex(SeratoLoopReadbackError, "one matching track"):
            verify_loop_readback(self.before, after, PORTABLE_ID, "5.2.0", **EDIT)

    def test_rejects_an_incomplete_capture_and_a_noop(self):
        after = capture(self.root, "after", *self.expected)
        with self.assertRaisesRegex(SeratoLoopReadbackError, "exact Serato DJ Pro version"):
            verify_loop_readback(self.before, after, PORTABLE_ID, "5", **EDIT)
        with self.assertRaisesRegex(SeratoLoopReadbackError, "does not change the saved loop"):
            verify_loop_readback(self.before, after, PORTABLE_ID, "5.2.0", slot=0, start_ms=400, end_ms=3000)
        (after / "master.sqlite-wal").write_bytes(b"incomplete")
        with self.assertRaisesRegex(SeratoLoopReadbackError, "non-empty SQLite sidecar"):
            verify_loop_readback(self.before, after, PORTABLE_ID, "5.2.0", **EDIT)
