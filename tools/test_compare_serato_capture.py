from contextlib import closing
from pathlib import Path
import sqlite3
from tempfile import TemporaryDirectory
import unittest

from compare_serato_capture import SeratoCaptureError, compare_captures


SCHEMA = """
PRAGMA user_version = 203;
CREATE TABLE asset (id INTEGER PRIMARY KEY, portable_id TEXT, cue BLOB);
CREATE TABLE container (id INTEGER PRIMARY KEY, name TEXT, parent_id INTEGER, list_order INTEGER);
CREATE TABLE container_asset (id INTEGER PRIMARY KEY, container_id INTEGER, space_asset_id INTEGER, list_order INTEGER);
CREATE TABLE space_asset (id INTEGER PRIMARY KEY, asset_id INTEGER);
CREATE TABLE dj_asset_metadata (asset_id INTEGER PRIMARY KEY, bpm REAL, musical_key TEXT);
INSERT INTO asset VALUES (10, 'private/music/one.wav', x'00'), (20, 'private/music/two.wav', x'01');
INSERT INTO container VALUES (1, 'Private crate', NULL, 0), (2, 'Private folder', 1, 1);
INSERT INTO container_asset VALUES (7, 1, 31, 0), (8, 1, 32, 1);
INSERT INTO space_asset VALUES (31, 10), (32, 20);
INSERT INTO dj_asset_metadata VALUES (10, 120, '8A'), (20, 122, '8B');
"""


def capture(parent, name):
    folder = parent / name
    folder.mkdir()
    for role in ("root.sqlite", "master.sqlite"):
        with closing(sqlite3.connect(folder / role)) as database:
            database.create_collation("serato_sort", lambda left, right: (left > right) - (left < right))
            database.executescript(SCHEMA)
            if role == "master.sqlite":
                database.executescript("""
                    ALTER TABLE container ADD COLUMN external_container_id INTEGER;
                    UPDATE container SET external_container_id = id;
                    UPDATE container SET id = id + 100;
                    UPDATE container SET parent_id = parent_id + 100;
                    UPDATE container_asset SET container_id = container_id + 100;
                    CREATE INDEX vendor_sort ON container(name COLLATE serato_sort);
                """)
    return folder


def execute(path, sql):
    with closing(sqlite3.connect(path)) as connection:
        connection.create_collation("serato_sort", lambda left, right: (left > right) - (left < right))
        with connection:
            connection.executescript(sql)


def contents(folder):
    return {path.name: path.read_bytes() for path in folder.iterdir()}


class SeratoCaptureTests(unittest.TestCase):
    def compare(self, before, after):
        original = (contents(before), contents(after))
        try:
            return compare_captures(before, after)
        finally:
            self.assertEqual((contents(before), contents(after)), original)

    def test_reports_same_record_edits_per_database_without_values(self):
        with TemporaryDirectory() as directory:
            before = capture(Path(directory), "before")
            after = capture(Path(directory), "after")
            execute(after / "root.sqlite", "UPDATE container SET parent_id = 2 WHERE id = 1;")
            execute(after / "root.sqlite", "UPDATE dj_asset_metadata SET bpm = 131 WHERE asset_id = 10;")
            execute(after / "master.sqlite", "UPDATE container SET list_order = 7 WHERE id = 101;")
            result = self.compare(before, after)
            self.assertEqual(result["root.sqlite"]["user_version"], 203)
            self.assertEqual(result["root.sqlite"]["tables"]["container"]["changed"],
                             [{"id": 1, "columns": ["parent_id"]}])
            self.assertEqual(result["root.sqlite"]["tables"]["dj_asset_metadata"]["changed"],
                             [{"id": 10, "columns": ["bpm"]}])
            self.assertEqual(result["master.sqlite"]["tables"]["container"]["changed"],
                             [{"id": 101, "columns": ["list_order"]}])
            self.assertNotIn("Private crate", str(result))
            self.assertNotIn("private/music", str(result))

    def test_detects_a_new_record_with_the_same_media_path(self):
        with TemporaryDirectory() as directory:
            before = capture(Path(directory), "before")
            after = capture(Path(directory), "after")
            execute(after / "root.sqlite", "UPDATE asset SET id = 11 WHERE id = 10;")
            rows = self.compare(before, after)["root.sqlite"]["tables"]["asset"]
            self.assertEqual(rows, {"added": [11], "removed": [10], "changed": [], "unchanged": 1})

    def test_rejects_incomplete_or_differently_versioned_captures(self):
        with TemporaryDirectory() as directory:
            before = capture(Path(directory), "before")
            after = capture(Path(directory), "after")
            execute(after / "master.sqlite", "PRAGMA user_version = 204;")
            with self.assertRaisesRegex(SeratoCaptureError, "schema versions differ"):
                self.compare(before, after)
            execute(after / "master.sqlite", "PRAGMA user_version = 203; ALTER TABLE asset ADD COLUMN rating INTEGER;")
            with self.assertRaisesRegex(SeratoCaptureError, "schemas differ"):
                self.compare(before, after)
            (after / "master.sqlite").unlink()
            with self.assertRaisesRegex(SeratoCaptureError, "master.sqlite"):
                self.compare(before, after)

    def test_rejects_wal_capture_with_unmerged_changes(self):
        with TemporaryDirectory() as directory:
            before = capture(Path(directory), "before")
            after = capture(Path(directory), "after")
            with closing(sqlite3.connect(after / "root.sqlite")) as writer:
                writer.execute("PRAGMA journal_mode=WAL")
                writer.execute("UPDATE container SET list_order = 7 WHERE id = 1")
                writer.commit()
                with self.assertRaisesRegex(SeratoCaptureError, "non-empty SQLite sidecar"):
                    self.compare(before, after)

    def test_exposes_missing_and_unsupported_tables(self):
        with TemporaryDirectory() as directory:
            before = capture(Path(directory), "before")
            after = capture(Path(directory), "after")
            for folder in (before, after):
                execute(folder / "root.sqlite", "CREATE TABLE asset_auxiliary (asset_id INT, name TEXT, PRIMARY KEY (asset_id, name));")
            result = self.compare(before, after)["root.sqlite"]
            self.assertIn("space", result["unavailable_tables"])
            self.assertIn("asset_auxiliary", result["unavailable_tables"])

    def test_does_not_expose_non_integer_record_ids(self):
        with TemporaryDirectory() as directory:
            before = capture(Path(directory), "before")
            after = capture(Path(directory), "after")
            for folder in (before, after):
                execute(folder / "root.sqlite", """
                    CREATE TABLE asset_auxiliary (id INTEGER PRIMARY KEY) WITHOUT ROWID;
                    INSERT INTO asset_auxiliary VALUES ('private key text');
                """)
            with self.assertRaisesRegex(SeratoCaptureError, "non-integer value"):
                self.compare(before, after)


if __name__ == "__main__":
    unittest.main()
