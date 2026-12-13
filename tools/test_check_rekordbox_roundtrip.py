import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

from check_rekordbox_roundtrip import snapshot


SCRIPT = Path(__file__).with_name("check_rekordbox_roundtrip.py")
FIXTURE = SCRIPT.parents[1] / "docs/coordination/fixtures/rekordbox-roundtrip.xml"


class RekordboxRoundTripTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.output = Path(directory.name) / "export.xml"
        self.collection = ET.parse(FIXTURE)
        self.tracks = self.collection.findall("COLLECTION/TRACK")
        self.playlist = self.collection.find(".//NODE[@Type='1']")

    def verify(self):
        self.collection.write(self.output, encoding="utf-8")
        return subprocess.run(
            [sys.executable, str(SCRIPT), str(FIXTURE), str(self.output)], capture_output=True, text=True
        )

    def test_extracts_grid_cues_and_playlist(self):
        result = snapshot(FIXTURE)
        path = "/tmp/GenErik Sync/grid and cue.wav"
        track = result["tracks"][path]
        self.assertEqual(track["key"], "Am")
        self.assertEqual(track["grid"][1], {"start": "16.125", "bpm": "126", "meter": "4/4", "beat": 1})
        self.assertEqual(track["marks"][0]["end"], "10.125")
        self.assertEqual(track["marks"][1]["slot"], 0)
        playlist = result["playlists"]["children"][0]["children"][0]
        self.assertEqual(playlist["tracks"], ["/tmp/GenErik Sync/second.wav", path])

    def test_renumbering_and_numeric_formatting_preserve_preparation(self):
        self.tracks[0].set("TrackID", "42")
        self.playlist.findall("TRACK")[1].set("Key", "42")
        self.tracks[0].find("TEMPO").set("Bpm", "120,000")
        self.assertEqual(self.verify().returncode, 0)

    def test_location_keying_preserves_playlist_order(self):
        self.playlist.set("KeyType", "1")
        for item, track in zip(self.playlist.findall("TRACK"), reversed(self.tracks)):
            item.set("Key", track.get("Location").replace("file://localhost/", "file:///"))
        self.assertEqual(self.verify().returncode, 0)

    def test_detects_changed_grid_and_cleared_hotcue(self):
        self.tracks[0].find("TEMPO").set("Inizio", "0.175")
        self.tracks[0].remove(self.tracks[0].find("POSITION_MARK"))
        result = self.verify()
        self.assertEqual(result.returncode, 1)
        self.assertIn("0.175", result.stdout)
        self.assertIn("Hot Cue A", result.stdout)
        self.assertNotIn("Memory loop", result.stdout)

    def test_detects_reordered_playlist(self):
        first = self.playlist.findall("TRACK")[0]
        self.playlist.remove(first)
        self.playlist.append(first)
        result = self.verify()
        self.assertEqual(result.returncode, 1)
        self.assertIn("/tmp/GenErik Sync/second.wav", result.stdout)

    def test_refuses_duplicate_track_and_unknown_playlist_reference(self):
        location = self.tracks[1].get("Location")
        self.tracks[1].set("Location", self.tracks[0].get("Location"))
        self.assertEqual(self.verify().returncode, 2)
        self.tracks[1].set("Location", location)
        self.playlist.findall("TRACK")[0].set("Key", "777")
        self.assertEqual(self.verify().returncode, 2)

    def test_rejects_document_type(self):
        self.output.write_text('<!DOCTYPE DJ_PLAYLISTS><DJ_PLAYLISTS Version="1.0.0"/>')
        with self.assertRaises(ValueError):
            snapshot(self.output)


if __name__ == "__main__":
    unittest.main()
