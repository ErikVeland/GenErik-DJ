import hashlib
import json
from pathlib import Path
import sqlite3
import struct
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

ANALYSIS_PATH = "/PIONEER/USBANLZ/123/example/ANLZ0000.DAT"
MEDIA_PATH = "C:/Music/Set A/One.wav"


def analysis_file(media, beats=None, extended=None):
    def tag(code, header, payload):
        return struct.pack(">4sII", code, 12 + len(header), 12 + len(header) + len(payload)) + header + payload

    path = (media + "\0").encode("utf-16be")
    data = tag(b"PPTH", struct.pack(">I", len(path)), path)
    if beats is not None:
        header = struct.pack(">III", 0, 0x80000, len(beats))
        data += tag(b"PQTZ", header, b"".join(struct.pack(">HHI", *beat) for beat in beats))
    if extended is not None:
        data += tag(b"PQT2", extended[:44], extended[44:])
    return struct.pack(">4sII", b"PMAI", 28, 28 + len(data)) + bytes(16) + data


def extended_grid(beats, layout=0x01000002):
    anchors = b"".join(struct.pack(">HHI", *beat) for beat in (beats[0], beats[-1])) if beats else bytes(16)
    checksum = sum(sum(beat) for beat in beats) & 0xffffffff
    return (struct.pack(">III", 0, layout, 0) + anchors
            + struct.pack(">IIII", len(beats), checksum, 0, 0) + bytes(2 * len(beats)))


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

    def analysis_roots(self):
        roots = (self.root / "analysis-before", self.root / "analysis-after")
        for database, root in zip((self.before, self.after), roots):
            with sqlite3.connect(database) as connection:
                connection.execute("ALTER TABLE djmdContent ADD COLUMN AnalysisDataPath TEXT")
                connection.execute("UPDATE djmdContent SET AnalysisDataPath = ? WHERE ID = '10'", (ANALYSIS_PATH,))
            (root / ANALYSIS_PATH[1:]).parent.mkdir(parents=True)
        return roots

    def grid_report(self, before_root, after_root):
        report = compare_captures(self.before, self.after, before_analysis=before_root, after_analysis=after_root)
        return report, next(track for track in report["analysis_grids"]["tracks"] if track["id"] == "10")

    def test_binds_changed_beats_and_extended_grid_to_the_same_content(self):
        before, after = self.analysis_roots()
        beats = [(1, 12400, 375), (2, 12400, 858)]
        for root, events in ((before, beats), (after, [beats[0], (3, 12600, 850)])):
            path = root / ANALYSIS_PATH[1:]
            path.write_bytes(analysis_file(MEDIA_PATH, events))
            path.with_suffix(".EXT").write_bytes(analysis_file(MEDIA_PATH, extended=extended_grid(events)))
        inputs = [path for root in (before, after) for path in root.rglob("ANLZ0000.*")]
        hashes = [hashlib.sha256(path.read_bytes()).hexdigest() for path in inputs]
        report, track = self.grid_report(before, after)
        self.assertEqual(report["tables"]["djmdContent"]["changed"], [])
        self.assertEqual(track["primary"]["status"], "changed")
        self.assertEqual(track["primary"]["first_difference"], {
            "index": 1, "before": {"bar_beat": 2, "bpm_x100": 12400, "time_ms": 858},
            "after": {"bar_beat": 3, "bpm_x100": 12600, "time_ms": 850},
        })
        self.assertEqual(track["extended"]["status"], "changed")
        self.assertEqual(track["extended"]["after"]["beat_count"], 2)
        self.assertEqual(track["grid_pair"], {
            "before": {"status": "consistent"},
            "after": {"status": "consistent"},
        })
        self.assertEqual([hashlib.sha256(path.read_bytes()).hexdigest() for path in inputs], hashes)
        self.assertNotIn("Set A", json.dumps(report["analysis_grids"]))

    def test_detects_an_outdated_extended_grid_when_only_an_interior_beat_moves(self):
        before, after = self.analysis_roots()
        original = [(1, 12400, 375), (2, 12400, 858), (3, 12400, 1342)]
        edited = [original[0], (2, 12400, 870), original[-1]]
        for root, beats in ((before, original), (after, edited)):
            path = root / ANALYSIS_PATH[1:]
            path.write_bytes(analysis_file(MEDIA_PATH, beats))
            path.with_suffix(".EXT").write_bytes(analysis_file(MEDIA_PATH, extended=extended_grid(original)))
        _, track = self.grid_report(before, after)
        self.assertEqual(track["primary"]["status"], "changed")
        self.assertEqual(track["extended"]["status"], "unchanged")
        self.assertEqual(track["grid_pair"], {
            "before": {"status": "consistent"},
            "after": {"status": "different", "fields": ["primary_checksum"]},
        })

    def test_checks_extended_grid_length_and_reports_an_unknown_layout(self):
        before, after = self.analysis_roots()
        path = after / ANALYSIS_PATH[1:]
        beats = [(1, 12400, 375)]
        path.write_bytes(analysis_file(MEDIA_PATH, beats))
        ext = path.with_suffix(".EXT")
        ext.write_bytes(analysis_file(MEDIA_PATH, extended=extended_grid(beats)[:-2]))
        _, track = self.grid_report(before, after)
        self.assertEqual(track["extended"]["after"]["issue"], "Invalid extended beatgrid length.")
        self.assertEqual(track["grid_pair"]["after"]["status"], "unverified")
        ext.write_bytes(analysis_file(MEDIA_PATH, extended=extended_grid(beats, layout=0xf0000002)))
        _, track = self.grid_report(before, after)
        self.assertIn("grid_sha256", track["extended"]["after"])
        self.assertEqual(track["grid_pair"]["after"], {
            "status": "unverified", "issue": "Extended beatgrid layout is unsupported."
        })

    def test_checks_the_full_media_path_and_treats_missing_tags_as_unknown(self):
        before, after = self.analysis_roots()
        (before / ANALYSIS_PATH[1:]).write_bytes(analysis_file(MEDIA_PATH, []))
        path = after / ANALYSIS_PATH[1:]
        for media in ("C:/Other/One.wav", "?/One.wav"):
            with self.subTest(media=media):
                path.write_bytes(analysis_file(media, []))
                _, track = self.grid_report(before, after)
                self.assertEqual(track["primary"]["status"], "unverified")
                self.assertEqual(track["primary"]["after"]["issue"], "Analysis media path does not match the database.")
        path.write_bytes(analysis_file(MEDIA_PATH))
        _, track = self.grid_report(before, after)
        self.assertEqual(track["primary"]["status"], "unverified")
        self.assertEqual(track["primary"]["before"]["beat_count"], 0)
        self.assertEqual(track["primary"]["after"]["issue"], "Primary beatgrid tag is missing.")
        self.assertEqual(track["extended"]["status"], "unverified")

    def test_refuses_an_ambiguous_or_replaced_native_identity(self):
        before, after = self.analysis_roots()
        self.edit_after("UPDATE djmdContent SET UUID = 'demo-content-b' WHERE ID = '10';")
        _, track = self.grid_report(before, after)
        self.assertEqual(track["identity"], "unverified")
        self.assertEqual(track["primary"]["status"], "unverified")

    def test_rejects_analysis_path_traversal_and_incomplete_tags(self):
        before, after = self.analysis_roots()
        baseline = analysis_file(MEDIA_PATH, [(1, 12400, 375)])
        (before / ANALYSIS_PATH[1:]).write_bytes(baseline)
        path = after / ANALYSIS_PATH[1:]
        path.write_bytes(baseline[:-1])
        _, track = self.grid_report(before, after)
        self.assertEqual(track["primary"]["status"], "unverified")
        self.assertEqual(track["primary"]["after"]["issue"], "Invalid analysis file header.")
        path.with_suffix(".EXT").write_bytes(analysis_file(MEDIA_PATH, extended=extended_grid([]) + b"\0"))
        _, track = self.grid_report(before, after)
        self.assertEqual(track["extended"]["after"]["issue"], "Invalid extended beatgrid layout.")
        self.edit_after("UPDATE djmdContent SET AnalysisDataPath = '/PIONEER/USBANLZ/../../other.DAT' WHERE ID = '10';")
        _, track = self.grid_report(before, after)
        self.assertEqual(track["primary"]["after"]["issue"], "Analysis path is outside the capture layout.")

    def test_does_not_follow_an_analysis_symlink_out_of_the_capture(self):
        before, after = self.analysis_roots()
        original = self.root / "outside.DAT"
        original.write_bytes(analysis_file(MEDIA_PATH, [(1, 12400, 375)]))
        (before / ANALYSIS_PATH[1:]).write_bytes(original.read_bytes())
        (after / ANALYSIS_PATH[1:]).symlink_to(original)
        _, track = self.grid_report(before, after)
        self.assertEqual(track["primary"]["status"], "unverified")
        self.assertEqual(track["primary"]["after"]["issue"], "Analysis file is inaccessible or unsafe.")

    def test_requires_both_analysis_capture_roots(self):
        before, _ = self.analysis_roots()
        with self.assertRaisesRegex(RekordboxCaptureError, "both analysis capture directories"):
            compare_captures(self.before, self.after, before_analysis=before)


if __name__ == "__main__":
    unittest.main()
