import json
from pathlib import Path
import tempfile
import unittest
from xml.etree import ElementTree as ET

from compare_traktor_capture import MAX_BYTES, MAX_DEPTH, TraktorCaptureError, compare_captures, verify_restart_readback


COLLECTION = """<?xml version="1.0" encoding="UTF-8"?>
<NML VERSION="20">
  <HEAD PROGRAM="Traktor Pro 4"/>
  <COLLECTION ENTRIES="2">
    <ENTRY AUDIO_ID="first fingerprint" TITLE="First private title">
      <LOCATION VOLUME="Music" DIR="/:Set A/:" FILE="One.mp3" VOLUMEID="Disk"/>
      <TEMPO BPM="124"/>
      <MUSICAL_KEY VALUE="5"/>
      <CUE_V2 TYPE="4" START="938" HOTCUE="-1"><GRID BPM="124"/></CUE_V2>
      <CUE_V2 TYPE="4" START="1938" HOTCUE="-1"><GRID BPM="126"/></CUE_V2>
      <CUE_V2 TYPE="0" START="2000" HOTCUE="0"/>
      <CUE_V2 TYPE="5" START="3000" LEN="2000" HOTCUE="1"/>
      <VENDOR_INFO UNKNOWN="retain"/>
    </ENTRY>
    <ENTRY AUDIO_ID="second fingerprint">
      <LOCATION VOLUME="Music" DIR="/:Set B/:" FILE="One.mp3" VOLUMEID="Disk"/>
    </ENTRY>
  </COLLECTION>
  <PLAYLISTS>
    <NODE TYPE="FOLDER" NAME="Private folder"><SUBNODES COUNT="1">
      <NODE TYPE="PLAYLIST" NAME="Private playlist"><PLAYLIST ENTRIES="2">
        <ENTRY><PRIMARYKEY TYPE="TRACK" KEY="Music/:Set A/:One.mp3"/></ENTRY>
        <ENTRY><PRIMARYKEY TYPE="STEM" KEY="Music/:Set B/:One.mp3"/></ENTRY>
      </PLAYLIST></NODE>
    </SUBNODES></NODE>
  </PLAYLISTS>
</NML>
"""


class TraktorCaptureTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.before = Path(self.folder.name) / "before.nml"
        self.after = Path(self.folder.name) / "after.nml"
        self.staged = Path(self.folder.name) / "staged.nml"
        self.before.write_text(COLLECTION, encoding="utf-8")

    def compare_text(self, edited):
        self.after.write_text(edited, encoding="utf-8")
        return compare_captures(self.before, self.after)

    def test_reports_the_changed_grid_marker_separately_from_track_tempo_and_other_cues(self):
        edited = COLLECTION.replace('GRID BPM="126"', 'GRID BPM="127"')
        report = self.compare_text(edited)
        self.assertEqual(report["before"]["grid_markers"], 2)
        self.assertEqual(report["unchanged_tracks"], 1)
        self.assertEqual(report["changed_tracks"][0]["fields"], ["CUE_V2/GRID"])
        self.assertEqual(report["changed_sections"], [])
        self.assertEqual(self.before.read_text(encoding="utf-8"), COLLECTION)
        self.assertEqual(self.after.read_text(encoding="utf-8"), edited)
        self.assertNotIn("private", json.dumps(report).lower())
        self.assertNotIn("fingerprint", json.dumps(report).lower())

    def test_reports_tempo_key_and_hot_cue_changes(self):
        report = self.compare_text(COLLECTION.replace('TEMPO BPM="124"', 'TEMPO BPM="125"')
                                   .replace('VALUE="5"', 'VALUE="7"')
                                   .replace('START="2000"', 'START="2001"'))
        self.assertEqual(report["changed_tracks"][0]["fields"], ["CUE_V2", "MUSICAL_KEY", "TEMPO"])

    def test_reports_a_change_to_saved_loop_length(self):
        report = self.compare_text(COLLECTION.replace('LEN="2000"', 'LEN="2500"'))
        self.assertEqual(report["changed_tracks"][0]["fields"], ["CUE_V2"])

    def test_reports_a_new_location_as_a_replacement_even_when_the_audio_id_matches(self):
        report = self.compare_text(COLLECTION.replace('DIR="/:Set A/:"', 'DIR="/:Set C/:"'))
        self.assertEqual(len(report["added_tracks"]), 1)
        self.assertEqual(len(report["removed_tracks"]), 1)
        self.assertEqual(report["changed_tracks"], [])
        self.assertEqual(report["unchanged_tracks"], 1)
        self.assertEqual(report["before"]["exact_track_playlist_keys"], 1)
        self.assertEqual(report["after"]["exact_track_playlist_keys"], 0)

    def test_reports_a_changed_audio_id_at_the_same_location(self):
        report = self.compare_text(COLLECTION.replace("second fingerprint", "first fingerprint"))
        self.assertEqual(report["changed_tracks"][0]["fields"], ["@AUDIO_ID"])
        self.assertEqual(report["after"]["duplicate_audio_ids"], 1)
        self.assertEqual(report["added_tracks"], [])
        self.assertEqual(report["removed_tracks"], [])

    def test_reports_playlist_reorder_and_unknown_entry_edits(self):
        edited = ET.fromstring(COLLECTION)
        playlist = edited.find(".//PLAYLIST")
        playlist[:] = list(reversed(playlist))
        edited.find(".//VENDOR_INFO").set("UNKNOWN", "changed")
        report = self.compare_text(ET.tostring(edited, encoding="unicode"))
        self.assertEqual(report["changed_sections"], ["PLAYLISTS"])
        self.assertEqual(report["changed_tracks"][0]["fields"], ["VENDOR_INFO"])
        self.assertEqual(report["before"]["track_playlist_keys"], 1)
        self.assertEqual(report["before"]["stem_playlist_keys"], 1)

    def test_ignores_layout_and_attribute_order_with_the_same_values(self):
        reordered = COLLECTION.replace('VERSION="20"', 'VERSION=\'20\'')
        reordered = reordered.replace('VOLUME="Music" DIR="/:Set A/:"', 'DIR="/:Set A/:" VOLUME="Music"')
        reordered = reordered.replace('TYPE="TRACK" KEY="Music/:Set A/:One.mp3"',
                                      'KEY="Music/:Set A/:One.mp3" TYPE="TRACK"')
        report = self.compare_text(reordered.replace("\n", ""))
        self.assertEqual(report["unchanged_tracks"], 2)
        self.assertEqual(report["changed_sections"], [])
        self.assertNotEqual(report["before"]["sha256"], report["after"]["sha256"])

    def test_rejects_unsupported_headers_invalid_counts_and_ambiguous_locations(self):
        invalid_edits = [
            COLLECTION.replace('VERSION="20"', 'VERSION="17"'),
            COLLECTION.replace('PROGRAM="Traktor Pro 4"', 'PROGRAM="Traktor DJ"'),
            COLLECTION.replace('COLLECTION ENTRIES="2"', 'COLLECTION ENTRIES="3"'),
            COLLECTION.replace('DIR="/:Set B/:"', 'DIR="/:Set A/:"'),
            COLLECTION.replace('FILE="One.mp3"', 'FILE=""'),
            COLLECTION.replace('encoding="UTF-8"', 'encoding="latin-1"'),
            COLLECTION.replace("<NML", '<!DOCTYPE NML SYSTEM "file:///private/input"><NML'),
        ]
        for case, edited in enumerate(invalid_edits):
            with self.subTest(case=case), self.assertRaises(TraktorCaptureError):
                self.compare_text(edited)

    def test_rejects_files_that_exceed_the_size_or_depth_limit(self):
        with self.after.open("wb") as file:
            file.truncate(MAX_BYTES + 1)
        with self.assertRaisesRegex(TraktorCaptureError, "16 MiB"):
            compare_captures(self.before, self.after)
        deep = "<NODE>" * MAX_DEPTH + "</NODE>" * MAX_DEPTH
        with self.assertRaisesRegex(TraktorCaptureError, "depth limit"):
            self.compare_text(COLLECTION.replace("</PLAYLISTS>", deep + "</PLAYLISTS>"))

    def verify_edit(self, staged, after, version="4.4.1"):
        self.staged.write_text(staged, encoding="utf-8")
        self.after.write_text(after, encoding="utf-8")
        return verify_restart_readback(self.before, self.staged, self.after, version)

    def test_readback_matches_an_exact_grid_and_cue_edit_on_the_same_entry(self):
        staged = COLLECTION.replace('GRID BPM="126"', 'GRID BPM="127"').replace('START="2000"', 'START="2125"')
        after = staged.replace('GRID BPM="127"', 'GRID BPM="127.000000"').replace('START="2125"', 'START="2125.0"')
        report = self.verify_edit(staged, after)
        self.assertTrue(report["matches_expected"])
        self.assertEqual(report["reported_traktor_version"], "4.4.1")
        self.assertEqual(report["proposal"]["changed_tracks"][0]["fields"], ["CUE_V2", "CUE_V2/GRID"])
        self.assertEqual(report["readback"]["changed_tracks"], [])
        self.assertEqual(self.before.read_text(encoding="utf-8"), COLLECTION)
        self.assertEqual(self.staged.read_text(encoding="utf-8"), staged)
        self.assertEqual(self.after.read_text(encoding="utf-8"), after)

    def test_wrong_values_replacement_tracks_and_playlist_edits_fail_readback(self):
        staged = COLLECTION.replace('VALUE="5"', 'VALUE="7"')
        for after in (COLLECTION, staged.replace('VALUE="7"', 'VALUE="8"'),
                      staged.replace('VALUE="7"', 'VALUE="0_7"'),
                      staged.replace('DIR="/:Set A/:"', 'DIR="/:Moved/:"'),
                      staged.replace('AUDIO_ID="first fingerprint"', 'AUDIO_ID="new fingerprint"'),
                      staged.replace('NAME="Private playlist"', 'NAME="Different playlist"')):
            with self.subTest(after=after):
                self.assertFalse(self.verify_edit(staged, after)["matches_expected"])

    def test_rejects_a_proposal_without_one_unique_entry_and_an_owned_edit(self):
        staged = COLLECTION.replace('GRID BPM="126"', 'GRID BPM="127"')
        invalid = (COLLECTION, COLLECTION.replace('GRID BPM="126"', 'GRID BPM="126.0"'),
                   staged.replace('AUDIO_ID="first fingerprint"', 'AUDIO_ID="edited fingerprint"'),
                   staged.replace('second fingerprint', 'first fingerprint'),
                   staged.replace('GRID BPM="127"', 'GRID BPM="127" UNKNOWN="changed"'),
                   staged.replace('UNKNOWN="retain"', 'UNKNOWN="changed"'),
                   staged.replace('NAME="Private playlist"', 'NAME="Different playlist"'))
        for proposal in invalid:
            with self.subTest(proposal=proposal), self.assertRaises(TraktorCaptureError):
                self.verify_edit(proposal, proposal)
        with self.assertRaisesRegex(TraktorCaptureError, "unique audio identity"):
            duplicate = COLLECTION.replace('second fingerprint', 'first fingerprint')
            self.before.write_text(duplicate, encoding="utf-8")
            self.verify_edit(duplicate.replace('GRID BPM="126"', 'GRID BPM="127"'), duplicate)

    def test_requires_an_exact_reported_version(self):
        staged = COLLECTION.replace('VALUE="5"', 'VALUE="7"')
        with self.assertRaisesRegex(TraktorCaptureError, "exact Traktor Pro 4 version"):
            self.verify_edit(staged, staged, "Traktor Pro 4")


if __name__ == "__main__":
    unittest.main()
