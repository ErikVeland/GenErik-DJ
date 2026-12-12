import hashlib
import json
from pathlib import Path
import sqlite3
import tempfile
import unittest

from compare_rekordbox_db_capture import RekordboxCaptureError, compare_captures


SCHEMA = """
CREATE TABLE djmdContent (ID TEXT PRIMARY KEY, UUID TEXT, FolderPath TEXT, BPM INTEGER);
CREATE TABLE djmdCue (ID TEXT PRIMARY KEY, ContentID TEXT, InMsec INTEGER);
CREATE TABLE contentCue (ID TEXT PRIMARY KEY, ContentID TEXT, Cues TEXT);
CREATE TABLE djmdPlaylist (ID TEXT PRIMARY KEY, ParentID TEXT, Name TEXT);
CREATE TABLE djmdSongPlaylist (ID TEXT PRIMARY KEY, PlaylistID TEXT, ContentID TEXT, TrackNo INTEGER);
CREATE TABLE djmdKey (ID TEXT PRIMARY KEY, ScaleName TEXT);
"""


class RekordboxDatabaseCaptureTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.before = self.root / "before.sqlite"
        self.after = self.root / "after.sqlite"
        with sqlite3.connect(self.before) as connection:
            connection.executescript(SCHEMA)
            connection.executemany("INSERT INTO djmdContent VALUES (?, ?, ?, ?)", [
                ("10", "demo-content-a", r"C:\Music\Set A\One.wav", 12400),
                ("2", "demo-content-b", "/Music/Set B/One.wav", 12600),
            ])
            connection.execute("INSERT INTO djmdCue VALUES ('cue-1', '10', 1000)")
            connection.execute("INSERT INTO contentCue VALUES ('mirror-1', '10', 'before')")
            connection.execute("INSERT INTO djmdPlaylist VALUES ('list-1', 'root', 'Private list')")
            connection.executemany("INSERT INTO djmdSongPlaylist VALUES (?, 'list-1', ?, ?)",
                                   [("member-1", "10", 1), ("member-2", "2", 2)])
        self.after.write_bytes(self.before.read_bytes())

    def edit_after(self, sql):
        with sqlite3.connect(self.after) as connection:
            connection.executescript(sql)

    def xml(self, *entries):
        tracks = "".join(f'<TRACK TrackID="{key}" Location="{url}"/>' for key, url in entries)
        path = self.root / "export.xml"
        path.write_text('<DJ_PLAYLISTS><PRODUCT Name="rekordbox" Version="6.6.2"/>'
                        f'<COLLECTION Entries="{len(entries)}">{tracks}</COLLECTION>'
                        '<PLAYLISTS><NODE Type="0" Name="ROOT" Count="0"/></PLAYLISTS></DJ_PLAYLISTS>',
                        encoding="utf-8")
        return path

    def test_compares_text_keys_cue_tables_and_membership_positions_without_values(self):
        self.edit_after("""
            UPDATE djmdContent SET BPM = 12800 WHERE ID = '10';
            UPDATE djmdCue SET InMsec = 1250 WHERE ID = 'cue-1';
            UPDATE contentCue SET Cues = 'new cue payload' WHERE ID = 'mirror-1';
            UPDATE djmdSongPlaylist SET TrackNo = 3 - TrackNo;
        """)
        hashes = [hashlib.sha256(p.read_bytes()).hexdigest() for p in (self.before, self.after)]
        result = compare_captures(self.before, self.after)
        self.assertEqual(result["tables"]["djmdContent"]["changed"], [{"id": "10", "columns": ["BPM"]}])
        self.assertEqual(result["tables"]["djmdCue"]["changed"], [{"id": "cue-1", "columns": ["InMsec"]}])
        self.assertEqual(result["tables"]["contentCue"]["changed"], [{"id": "mirror-1", "columns": ["Cues"]}])
        self.assertEqual(result["tables"]["djmdSongPlaylist"]["changed"], [
            {"id": "member-1", "columns": ["TrackNo"]}, {"id": "member-2", "columns": ["TrackNo"]},
        ])
        self.assertEqual([result["before_sha256"], result["after_sha256"]], hashes)
        self.assertEqual([hashlib.sha256(p.read_bytes()).hexdigest() for p in (self.before, self.after)], hashes)
        for protected in ("Private list", "Set A", "new cue payload", "demo-content-a"):
            self.assertNotIn(protected, json.dumps(result))

    def test_reports_content_replacement_even_if_the_path_stays_the_same(self):
        self.edit_after("""
            UPDATE djmdContent SET ID = '99' WHERE ID = '10';
            UPDATE djmdContent SET UUID = 'different-content' WHERE ID = '2';
        """)
        result = compare_captures(self.before, self.after)
        self.assertEqual(result["tables"]["djmdContent"]["added"], ["99"])
        self.assertEqual(result["tables"]["djmdContent"]["removed"], ["10"])
        self.assertEqual(result["tracks_with_changed_uuid"], ["2"])

    def test_pairs_xml_by_unique_full_location_without_assuming_ids_match(self):
        xml = self.xml(("999", "file://localhost/C:/Music/Set%20A/One.wav"),
                       ("2", "file:///Music/Set%20B/One.wav"),
                       ("10", "file:///Different/One.wav"))
        comparison = compare_captures(self.before, self.after, before_xml=xml)["before_xml"]
        self.assertEqual(comparison["product"], {"Name": "rekordbox", "Version": "6.6.2"})
        self.assertEqual(comparison["matches"], [
            {"xml_track_id": "2", "native_content_id": "2"},
            {"xml_track_id": "999", "native_content_id": "10"},
        ])
        self.assertEqual(comparison["matching_ids"], 1)
        self.assertEqual(comparison["unmatched_xml_tracks"], 1)

    def test_leaves_ambiguous_native_locations_unpaired(self):
        self.edit_after("INSERT INTO djmdContent SELECT '3', 'duplicate', FolderPath, BPM FROM djmdContent WHERE ID = '10';")
        xml = self.xml(("10", "file://localhost/C:/Music/Set%20A/One.wav"))
        comparison = compare_captures(self.before, self.after, after_xml=xml)["after_xml"]
        self.assertEqual(comparison["matches"], [])
        self.assertEqual(comparison["ambiguous_xml_tracks"], 1)

    def test_rejects_a_non_sqlite_file_and_an_unmerged_journal(self):
        self.after.write_bytes(b"Not a plaintext SQLite file")
        with self.assertRaisesRegex(RekordboxCaptureError, "plaintext"):
            compare_captures(self.before, self.after)
        self.after.write_bytes(self.before.read_bytes())
        self.after.with_name("after.sqlite-wal").write_bytes(b"unmerged")
        with self.assertRaisesRegex(RekordboxCaptureError, "sidecar"):
            compare_captures(self.before, self.after)

    def test_rejects_a_schema_change(self):
        self.edit_after("ALTER TABLE djmdCue ADD COLUMN AnotherField TEXT;")
        with self.assertRaisesRegex(RekordboxCaptureError, "schemas differ"):
            compare_captures(self.before, self.after)


if __name__ == "__main__":
    unittest.main()
