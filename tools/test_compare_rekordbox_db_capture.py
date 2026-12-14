from contextlib import closing
import hashlib
import json
from pathlib import Path
import sqlite3
import struct
import subprocess
import sys
import tempfile
import unittest

from compare_rekordbox_db_capture import RekordboxCaptureError, compare_captures


SCHEMA = """
CREATE TABLE djmdContent (ID TEXT PRIMARY KEY, UUID TEXT, FolderPath TEXT, BPM INTEGER);
CREATE TABLE djmdCue (ID TEXT PRIMARY KEY, ContentID TEXT, InMsec INTEGER, OutMsec INTEGER, Kind INTEGER, rb_local_deleted INTEGER);
CREATE TABLE contentCue (ID TEXT PRIMARY KEY, ContentID TEXT, Cues TEXT);
CREATE TABLE djmdPlaylist (ID TEXT PRIMARY KEY, UUID TEXT, ParentID TEXT, Name TEXT, Attribute INTEGER);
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
        with closing(sqlite3.connect(self.before)) as connection, connection:
            connection.executescript(SCHEMA)
            connection.executemany("INSERT INTO djmdContent VALUES (?, ?, ?, ?)", [
                ("10", "demo-content-a", r"C:\Music\Set A\One.wav", 12400),
                ("2", "demo-content-b", "/Music/Set B/One.wav", 12600),
            ])
            connection.execute("INSERT INTO djmdCue VALUES ('cue-1', '10', 1000, -1, 1, 0)")
            connection.execute("INSERT INTO contentCue VALUES ('mirror-1', '10', 'before')")
            connection.executemany("INSERT INTO djmdPlaylist VALUES (?, ?, ?, ?, ?)", [
                ("folder-a", "demo-folder-a", "root", "First folder", 1),
                ("folder-b", "demo-folder-b", "root", "Second folder", 1),
                ("list-1", "demo-playlist", "folder-a", "Private list", 0),
            ])
            connection.executemany("INSERT INTO djmdSongPlaylist VALUES (?, 'list-1', ?, ?)",
                                   [("member-1", "10", 1), ("member-2", "2", 2)])
        self.after.write_bytes(self.before.read_bytes())

    def edit_after(self, sql):
        with closing(sqlite3.connect(self.after)) as connection, connection:
            connection.executescript(sql)

    def xml(self, *entries, playlist_tree='<NODE Type="0" Name="ROOT" Count="0"/>'):
        tracks = "".join(f'<TRACK TrackID="{key}" Location="{url}"/>' for key, url in entries)
        path = self.root / "export.xml"
        path.write_text('<DJ_PLAYLISTS><PRODUCT Name="rekordbox" Version="6.6.2"/>'
                        f'<COLLECTION Entries="{len(entries)}">{tracks}</COLLECTION>'
                        f'<PLAYLISTS>{playlist_tree}</PLAYLISTS></DJ_PLAYLISTS>',
                        encoding="utf-8")
        return path

    def playlist_report(self):
        return compare_captures(self.before, self.after)["native_playlists"]

    def readback_xml(self, name, *, bpm, cue, version="6.6.2", track_id=101, slot=0, loop_end=None):
        path = self.root / f"{name}.xml"
        mark = ''
        if cue is not None:
            loop = f' End="{loop_end}"' if loop_end is not None else ''
            mark = f'<POSITION_MARK Type="{4 if loop else 0}" Num="{slot}" Start="{cue}"{loop}/>'
        path.write_text(
            f'<DJ_PLAYLISTS><PRODUCT Name="rekordbox" Version="{version}"/>'
            f'<COLLECTION Entries="2"><TRACK TrackID="{track_id}" AverageBpm="{bpm}" '
            f'Location="file://localhost/C:/Music/Set%20A/One.wav">'
            f'{mark}</TRACK>'
            '<TRACK TrackID="202" Location="file:///Music/Set%20B/One.wav"/>'
            '</COLLECTION><PLAYLISTS><NODE Type="0" Name="ROOT" Count="0"/></PLAYLISTS></DJ_PLAYLISTS>',
            encoding="utf-8",
        )
        return path

    def readback_fixture(self):
        return {
            "before_xml": self.readback_xml("before", bpm=124, cue=1.0),
            "after_xml": self.readback_xml("restarted", bpm=128, cue=1.25),
            "expected_xml": self.readback_xml("expected", bpm=128, cue=1.25, track_id=9001),
        }

    def test_verifies_the_expected_export_and_the_existing_native_records(self):
        self.edit_after("""
            UPDATE djmdContent SET BPM = 12800 WHERE ID = '10';
            UPDATE djmdCue SET InMsec = 1250 WHERE ID = 'cue-1';
        """)
        inputs = self.readback_fixture()
        result = compare_captures(self.before, self.after, **inputs)["restart_readback"]
        self.assertEqual(result["status"], "pass")
        self.assertEqual(result["reported_rekordbox_version"], "6.6.2")
        self.assertEqual(result["exported_tracks"], 2)
        self.assertEqual(result["expected_xml_sha256"], hashlib.sha256(inputs["expected_xml"].read_bytes()).hexdigest())
        self.assertTrue(all(result["checks"].values()))
        self.assertNotIn("Set A", json.dumps(result))
        self.assertNotIn("demo-content-a", json.dumps(result))

    def test_fails_if_the_export_matches_but_a_native_identity_changes(self):
        cases = (
            "UPDATE djmdContent SET ID = '99' WHERE ID = '10';",
            "UPDATE djmdContent SET UUID = 'replacement' WHERE ID = '10';",
            "UPDATE djmdContent SET UUID = 'demo-content-b' WHERE ID = '10';",
            "UPDATE djmdContent SET UUID = '' WHERE ID = '10';",
            "UPDATE djmdContent SET FolderPath = 'C:/Music/Set A/One.wav' WHERE ID = '2';",
            "INSERT INTO djmdContent VALUES ('extra', 'extra-uuid', '/Music/Extra.wav', 12400);",
        )
        inputs = self.readback_fixture()
        for edit in cases:
            with self.subTest(edit=edit):
                self.after.write_bytes(self.before.read_bytes())
                self.edit_after(edit)
                result = compare_captures(self.before, self.after, **inputs)["restart_readback"]
                self.assertEqual(result["status"], "fail")
                self.assertTrue(result["checks"]["export_matches_expected"])
                self.assertFalse(result["checks"]["native_inventory_stable"] and result["checks"]["export_links_stable"])

    def test_fails_on_ignored_edits_replaced_xml_ids_and_unknown_versions(self):
        examples = (
            ({"bpm": 124, "cue": 1}, "export_matches_expected"),
            ({"bpm": 128, "cue": 1.25, "track_id": 999}, "export_matches_expected"),
            ({"bpm": 128, "cue": 1.25, "version": "7.3.0"}, "same_reported_version"),
            ({"bpm": 128, "cue": 1.25, "version": ""}, "same_reported_version"),
        )
        inputs = self.readback_fixture()
        for values, failed_check in examples:
            with self.subTest(values=values):
                inputs["after_xml"] = self.readback_xml("restarted", **values)
                result = compare_captures(self.before, self.after, **inputs)["restart_readback"]
                self.assertEqual(result["status"], "fail")
                self.assertFalse(result["checks"][failed_check])

    def test_fails_if_expected_xml_does_not_describe_an_edit(self):
        inputs = self.readback_fixture()
        inputs["expected_xml"] = inputs["after_xml"] = inputs["before_xml"]
        result = compare_captures(self.before, self.after, **inputs)["restart_readback"]
        self.assertEqual(result["status"], "fail")
        self.assertFalse(result["checks"]["expected_xml_has_edit"])

    def test_rejects_the_expected_xml_bpm_if_the_native_record_ignored_it(self):
        inputs = self.readback_fixture()
        result = compare_captures(self.before, self.after, **inputs)["restart_readback"]
        self.assertEqual(result["status"], "fail")
        self.assertTrue(result["checks"]["export_matches_expected"])
        self.assertTrue(result["checks"]["export_links_stable"])
        self.assertFalse(result["checks"]["native_bpm_matches_expected"])
        self.assertEqual(result["native_bpm_tracks"], 1)

    def test_does_not_require_a_bpm_change_for_a_cue_only_export(self):
        inputs = self.readback_fixture()
        inputs["expected_xml"] = self.readback_xml("expected", bpm=124, cue=1.25)
        inputs["after_xml"] = self.readback_xml("restarted", bpm=124, cue=1.25)
        self.edit_after("UPDATE djmdCue SET InMsec = 1250 WHERE ID = 'cue-1';")
        result = compare_captures(self.before, self.after, **inputs)["restart_readback"]
        self.assertEqual(result["status"], "pass")
        self.assertNotIn("native_bpm_matches_expected", result["checks"])
        self.assertEqual(result["native_bpm_tracks"], 0)

    def test_rejects_unchanged_wrong_or_ambiguous_native_hot_cue(self):
        before = self.readback_xml("before", bpm=124, cue=1)
        expected = self.readback_xml("expected", bpm=124, cue=1.25)
        edits = (
            "SELECT 1;",
            "UPDATE djmdCue SET InMsec = 1240 WHERE ID = 'cue-1';",
            "UPDATE djmdCue SET InMsec = 1250, Kind = 2 WHERE ID = 'cue-1';",
            "UPDATE djmdCue SET InMsec = 1250, ContentID = '2' WHERE ID = 'cue-1';",
            "UPDATE djmdCue SET InMsec = 1250, rb_local_deleted = 1 WHERE ID = 'cue-1';",
            "INSERT INTO djmdCue VALUES ('duplicate', '10', 1250, -1, 1, 0);",
        )
        for edit in edits:
            with self.subTest(edit=edit):
                self.after.write_bytes(self.before.read_bytes())
                self.edit_after(edit)
                report = compare_captures(self.before, self.after, before_xml=before, after_xml=expected,
                                          expected_xml=expected)["restart_readback"]
                self.assertTrue(report["checks"]["export_matches_expected"])
                self.assertEqual(report["status"], "fail")
                self.assertFalse(report["checks"]["native_hotcue_positions_match_expected"])

    def test_checks_pad_d_loop_end_and_clear_in_native_capture(self):
        before = self.readback_xml("before", bpm=124, cue=None)
        loop = self.readback_xml("loop", bpm=124, cue=1.25, slot=3, loop_end=2.5)
        self.edit_after("DELETE FROM djmdCue WHERE ID = 'cue-1';")
        self.before.write_bytes(self.after.read_bytes())
        self.edit_after("INSERT INTO djmdCue VALUES ('loop', '10', 1250, 2600, 5, 0);")
        for end, expected_status in [(2600, "fail"), (2500, "pass")]:
            with self.subTest(end=end):
                self.edit_after(f"UPDATE djmdCue SET OutMsec = {end} WHERE ID = 'loop';")
                report = compare_captures(self.before, self.after, before_xml=before, after_xml=loop,
                                          expected_xml=loop)["restart_readback"]
                self.assertEqual(report["status"], expected_status)
        self.before.write_bytes(self.after.read_bytes())
        self.edit_after("UPDATE djmdCue SET rb_local_deleted = 1 WHERE ID = 'loop';")
        report = compare_captures(self.before, self.after, before_xml=loop, after_xml=before,
                                  expected_xml=before)["restart_readback"]
        self.assertEqual(report["status"], "pass")
        self.assertEqual(report["native_hotcue_slots"], 1)

    def test_rejects_a_native_bpm_mismatch_in_the_before_capture(self):
        self.edit_after("UPDATE djmdContent SET BPM = 12800 WHERE ID = '10';")
        self.before.write_bytes(self.after.read_bytes())
        result = compare_captures(self.before, self.after, **self.readback_fixture())["restart_readback"]
        self.assertEqual(result["status"], "fail")
        self.assertFalse(result["checks"]["native_bpm_matches_expected"])

    def test_requires_a_native_bpm_change_even_if_both_exports_are_within_tolerance(self):
        before = self.readback_xml("before", bpm=123.995, cue=1)
        expected = self.readback_xml("expected", bpm=124.006, cue=1)
        result = compare_captures(self.before, self.after, before_xml=before, after_xml=expected,
                                  expected_xml=expected)["restart_readback"]
        self.assertEqual(result["status"], "fail")
        self.assertFalse(result["checks"]["native_bpm_matches_expected"])

    def test_cli_keeps_a_failure_report_for_an_ignored_edit(self):
        inputs = self.readback_fixture()
        run = subprocess.run([
            sys.executable, str(Path(__file__).with_name("compare_rekordbox_db_capture.py")),
            str(self.before), str(self.after), "--before-xml", str(inputs["before_xml"]),
            "--after-xml", str(inputs["before_xml"]), "--expected-xml", str(inputs["expected_xml"]),
        ], capture_output=True, text=True)
        self.assertEqual(run.returncode, 1, run.stderr)
        self.assertEqual(json.loads(run.stdout)["restart_readback"]["status"], "fail")

    def test_readback_requires_both_vendor_exports(self):
        inputs = self.readback_fixture()
        with self.assertRaisesRegex(RekordboxCaptureError, "both.*exports"):
            compare_captures(self.before, self.after, expected_xml=inputs["expected_xml"])

    def test_verifies_the_same_playlist_after_a_folder_move_and_member_reorder(self):
        self.edit_after("""
            UPDATE djmdPlaylist SET ParentID = 'folder-b' WHERE ID = 'list-1';
            UPDATE djmdSongPlaylist SET TrackNo = 3 - TrackNo;
            INSERT INTO djmdSongPlaylist VALUES ('member-3', 'list-1', '10', 3);
        """)
        report = self.playlist_report()
        saved = next(entry for entry in report["entries"] if entry["id"] == "list-1")
        self.assertEqual(saved["identity"], "same")
        self.assertEqual(saved["folder_placement"], "changed")
        self.assertEqual(saved["member_order"], {"status": "changed", "before_count": 2, "after_count": 3})
        self.assertEqual(report["added"], [])
        self.assertEqual(report["removed"], [])
        for protected in ("Private list", "First folder", "Second folder", "demo-playlist"):
            self.assertNotIn(protected, json.dumps(report))

    def test_reports_identity_replacement_even_when_the_playlist_name_matches(self):
        self.edit_after("UPDATE djmdPlaylist SET UUID = 'replacement' WHERE ID = 'list-1';")
        report = self.playlist_report()
        saved = next(entry for entry in report["entries"] if entry["id"] == "list-1")
        self.assertEqual(saved["identity"], "unverified")
        self.assertEqual(saved["member_order"]["status"], "unverified")
        self.assertEqual(saved["folder_placement"], "unverified")

        self.edit_after("UPDATE djmdPlaylist SET ID = 'list-2' WHERE ID = 'list-1';")
        report = self.playlist_report()
        self.assertEqual(report["added"], ["list-2"])
        self.assertEqual(report["removed"], ["list-1"])

    def test_flags_ambiguous_track_order_folder_cycles_and_member_replacements(self):
        self.edit_after("""
            UPDATE djmdPlaylist SET ParentID = 'folder-a' WHERE ID = 'folder-a';
            UPDATE djmdSongPlaylist SET TrackNo = 1;
        """)
        saved = next(entry for entry in self.playlist_report()["entries"] if entry["id"] == "list-1")
        self.assertEqual(saved["identity"], "same")
        self.assertEqual(saved["member_order"]["status"], "unverified")
        self.assertEqual(saved["folder_placement"], "unverified")

        self.edit_after("""
            UPDATE djmdPlaylist SET ParentID = 'root' WHERE ID = 'folder-a';
            UPDATE djmdSongPlaylist SET TrackNo = 2 WHERE ID = 'member-2';
            UPDATE djmdContent SET UUID = 'replacement-content' WHERE ID = '10';
        """)
        saved = next(entry for entry in self.playlist_report()["entries"] if entry["id"] == "list-1")
        self.assertEqual(saved["member_order"]["status"], "unverified")
        self.assertEqual(saved["folder_placement"], "unchanged")

        self.edit_after("""
            UPDATE djmdContent SET ID = '99', UUID = 'demo-content-a' WHERE ID = '10';
            UPDATE djmdSongPlaylist SET ContentID = '99' WHERE ID = 'member-1';
        """)
        saved = next(entry for entry in self.playlist_report()["entries"] if entry["id"] == "list-1")
        self.assertEqual(saved["member_order"]["status"], "unverified")

    def test_pairs_xml_playlists_only_when_path_and_order_agree(self):
        tree = ('<NODE Type="0" Name="ROOT" Count="1"><NODE Type="0" Name="First folder" Count="1">'
                '<NODE Type="1" Name="Private list" KeyType="0" Entries="2">'
                '<TRACK Key="101"/><TRACK Key="202"/></NODE></NODE></NODE>')
        xml = self.xml(("101", "file://localhost/C:/Music/Set%20A/One.wav"),
                       ("202", "file:///Music/Set%20B/One.wav"), playlist_tree=tree)
        paired = compare_captures(self.before, self.after, before_xml=xml)["before_xml"]["playlists"]
        self.assertEqual([entry["native_playlist_id"] for entry in paired["matches"]], ["list-1"])
        self.assertEqual(paired["matches"][0]["member_count"], 2)
        self.assertNotIn("Private list", json.dumps(paired))

        self.edit_after("UPDATE djmdSongPlaylist SET TrackNo = 3 - TrackNo;")
        reversed_order = compare_captures(self.before, self.after, after_xml=xml)["after_xml"]["playlists"]
        self.assertEqual(reversed_order["matches"], [])
        self.assertEqual(reversed_order["unverified"], 1)

        self.edit_after("INSERT INTO djmdPlaylist VALUES ('other', 'other-uuid', 'folder-a', 'Private list', 0);")
        duplicate = compare_captures(self.before, self.after, after_xml=xml)["after_xml"]["playlists"]
        self.assertEqual(duplicate["matches"], [])
        self.assertEqual(duplicate["ambiguous"], 1)

    def test_playlist_identity_capture_binds_the_export_and_survives_a_folder_move(self):
        def tree(folder):
            return (f'<NODE Type="0" Name="ROOT" Count="1"><NODE Type="0" Name="{folder}" Count="1">'
                    '<NODE Type="1" Name="Private list" KeyType="0" Entries="3">'
                    '<TRACK Key="101"/><TRACK Key="202"/><TRACK Key="101"/></NODE></NODE></NODE>')

        for database in (self.before, self.after):
            with closing(sqlite3.connect(database)) as connection, connection:
                connection.execute("UPDATE djmdPlaylist SET Name = 'Música / 夜' WHERE ID = 'folder-a'")
                connection.execute("INSERT INTO djmdSongPlaylist VALUES ('member-3', 'list-1', '10', 3)")
        entries = ("101", "file://localhost/C:/Music/Set%20A/One.wav"), ("202", "file:///Music/Set%20B/One.wav")
        original = self.xml(*entries, playlist_tree=tree("Música / 夜"))
        before = compare_captures(self.before, self.after, before_xml=original)["before_xml"]["playlist_identities"]
        self.assertEqual(before, {
            "schema_version": 1,
            "xml_sha256": hashlib.sha256(original.read_bytes()).hexdigest(),
            "playlists": [{"native_id": "list-1", "member_count": 3,
                           "record_fingerprint": "ad363838619263f1978569fdb5fd404cc078be4635fc84a66784c5e7f9db241c",
                           "path_fingerprint": "1aec8849d6887ffcabfd846cda060aab999c9e4d4a3b59d79d4691541ed96b8a"}],
            "folders": [{"native_id": "folder-a",
                         "record_fingerprint": "fb9da195b2f419fbeeccd13d3bd8ce7a02a9853ba003d6751bac5c7c7ab3b186",
                         "path_fingerprint": "c42a1978cf2772ef1511df07e187a867b87a0c8d9be4ff8c8e4ee0009128d1b2"}],
        })

        self.edit_after("UPDATE djmdPlaylist SET ParentID = 'folder-b' WHERE ID = 'list-1';")
        edited = self.xml(*entries, playlist_tree=tree("Second folder"))
        after = compare_captures(self.before, self.after, after_xml=edited)["after_xml"]["playlist_identities"]
        self.assertNotEqual(after["xml_sha256"], before["xml_sha256"])
        self.assertEqual(after["playlists"][0]["record_fingerprint"], before["playlists"][0]["record_fingerprint"])
        self.assertNotEqual(after["playlists"][0]["path_fingerprint"], before["playlists"][0]["path_fingerprint"])
        self.assertEqual(after["folders"][0]["native_id"], "folder-b")

        self.edit_after("UPDATE djmdSongPlaylist SET TrackNo = TrackNo % 3 + 1;")
        final = compare_captures(self.before, self.after, after_xml=edited)["after_xml"]["playlist_identities"]
        self.assertEqual(final["playlists"], [])

    def test_missing_native_playlist_identity_fields_are_unavailable(self):
        for database in (self.before, self.after):
            with closing(sqlite3.connect(database)) as connection, connection:
                connection.execute("ALTER TABLE djmdPlaylist DROP COLUMN UUID")
        self.assertEqual(self.playlist_report()["status"], "unavailable")

    def test_counts_deleted_members_and_playlists_as_removed_from_active_state(self):
        for database in (self.before, self.after):
            with closing(sqlite3.connect(database)) as connection, connection:
                connection.executescript("""
                    ALTER TABLE djmdPlaylist ADD COLUMN rb_local_deleted INTEGER DEFAULT 0;
                    ALTER TABLE djmdSongPlaylist ADD COLUMN rb_local_deleted INTEGER DEFAULT 0;
                    INSERT INTO djmdPlaylist VALUES ('retired', 'retired-uuid', 'root', 'Retired list', 0, 0);
                """)
        self.edit_after("""
            UPDATE djmdSongPlaylist SET rb_local_deleted = 1 WHERE ID = 'member-2';
            UPDATE djmdPlaylist SET rb_local_deleted = 1 WHERE ID = 'retired';
        """)
        report = self.playlist_report()
        self.assertEqual(report["removed"], ["retired"])
        saved = next(entry for entry in report["entries"] if entry["id"] == "list-1")
        self.assertEqual(saved["member_order"], {"status": "changed", "before_count": 2, "after_count": 1})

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
            with closing(sqlite3.connect(database)) as connection, connection:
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
