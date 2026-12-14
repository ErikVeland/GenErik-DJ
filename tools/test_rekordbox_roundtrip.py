import contextlib
import copy
import io
import json
import os
from pathlib import Path
import struct
import tempfile
import unittest
import unicodedata
from unittest.mock import patch
import wave
import xml.etree.ElementTree as ET

import rekordbox_roundtrip as harness


class ComparatorTests(unittest.TestCase):
    def setUp(self):
        self.original = harness.read_xml(harness.FIXTURE)
        self.variants = harness.make_variants(
            self.original,
            (Path("/disposable/GenErik Sync/grid and cue.wav"), Path("/disposable/GenErik Sync/second + café #2 %.wav")),
        )
        self.seed = self.variants["seed"]
        self.before = self.native(self.seed)

    def native(self, root):
        root = copy.deepcopy(root)
        mapping = {}
        for index, element in enumerate(root.findall("COLLECTION/TRACK")):
            mapping[element.get("TrackID")] = str(901 + index)
            element.set("TrackID", str(901 + index))
        for node in root.findall(".//NODE[@KeyType='0']"):
            for element in node.findall("TRACK"):
                element.set("Key", mapping[element.get("Key")])
        return root

    def compare(self, actual, expected=None, before=None, **options):
        return harness.compare_documents(
            self.seed if expected is None else expected,
            actual,
            self.before if before is None else before,
            **options,
        )

    def assertFails(self, report, category=None):
        self.assertEqual(report["status"], "fail")
        if category is not None:
            self.assertTrue(any(item["status"] == "fail" and item["category"] == category for item in report["checks"]), report)

    def test_original_fixture_changes_only_media_locations(self):
        wanted = copy.deepcopy(self.original)
        observed = copy.deepcopy(self.variants["original"])
        for root in (wanted, observed):
            for element in root.findall("COLLECTION/TRACK"):
                element.attrib.pop("Location")
        self.assertEqual(ET.tostring(wanted), ET.tostring(observed))
        self.assertEqual(harness.FIXTURE_COMMIT, "9e638090e5bbc4541be5a77579aa2e1d07191e44")

    def test_every_variant_is_valid_and_uses_exactly_two_media_paths(self):
        expected_paths = set(harness.snapshot(self.seed)["tracks"])
        self.assertEqual(len(expected_paths), 2)
        self.assertEqual(len(self.variants), 16)
        for name, document in self.variants.items():
            with self.subTest(case=name):
                self.assertEqual(set(harness.snapshot(document)["tracks"]), expected_paths)
                report = self.compare(self.native(document), expected=document)
                self.assertEqual(report["status"], "pass", report)
                self.assertEqual(report["automatic_sync"], "not_tested")

    def test_seed_retains_original_grid_and_has_distinct_memory_marks(self):
        first = next(iter(harness.snapshot(self.seed)["tracks"].values()))
        self.assertEqual(first["grids"], [
            {"start": 0.125, "bpm": 120.0, "meter": "4/4", "beat": 1},
            {"start": 16.125, "bpm": 126.0, "meter": "4/4", "beat": 1},
        ])
        memory = [mark for mark in first["marks"] if mark["slot"] == -1]
        self.assertEqual(len(memory), 3)
        self.assertEqual(sorted(mark["start"] for mark in memory), [4.125, 6.125, 8.125])
        self.assertEqual({mark["type"] for mark in memory}, {0, 4})

    def test_edit_oracles_have_explicit_expected_values(self):
        first = harness.track(self.variants["grid-edit"], "101")
        self.assertEqual(first.get("AverageBpm"), "124.00")
        self.assertEqual([item.get("Inizio") for item in first.findall("TEMPO")], ["0.375", "16.625"])
        self.assertEqual([item.get("Battito") for item in first.findall("TEMPO")], ["2", "3"])
        marks = harness.track(self.variants["cue-loop-edit"], "101").findall("POSITION_MARK")
        self.assertEqual([(mark.get("Start"), mark.get("End")) for mark in marks if mark.get("Type") == "4"], [("8.625", "11.125"), ("12.625", "15.125")])
        second = harness.track(self.variants["rekordbox-edit"], "202")
        self.assertEqual(second.find("TEMPO").get("Inizio"), "0.500")
        self.assertEqual(second.find("./POSITION_MARK[@Num='0']").get("Start"), "3.250")

    def test_source_ids_can_map_to_existing_native_ids(self):
        actual = self.native(self.seed)
        self.assertEqual(self.compare(actual)["status"], "pass")
        self.assertEqual(self.compare(actual, expected=self.variants["rekeyed"])["status"], "pass")
        self.assertEqual(self.compare(actual, expected=self.variants["location-keys"])["status"], "pass")

    def test_native_id_replacement_fails_even_with_identical_media_and_marks(self):
        actual = copy.deepcopy(self.before)
        harness.track(actual, "901").set("TrackID", "9901")
        for element in actual.findall(".//NODE/TRACK[@Key='901']"):
            element.set("Key", "9901")
        self.assertFails(self.compare(actual), "identity")

    def test_swapped_native_ids_between_paths_fail(self):
        actual = copy.deepcopy(self.before)
        first, second = actual.findall("COLLECTION/TRACK")
        first.set("TrackID", "902")
        second.set("TrackID", "901")
        self.assertFails(self.compare(actual), "identity")

    def test_before_export_is_required_to_cover_the_same_two_tracks(self):
        before = copy.deepcopy(self.before)
        before.find("COLLECTION").remove(harness.track(before, "902"))
        for node in before.findall(".//NODE[@Type='1']"):
            for member in node.findall("TRACK[@Key='902']"):
                node.remove(member)
        harness.update_counts(before)
        self.assertFails(self.compare(self.native(self.seed), before=before), "identity")

    def test_missing_native_ids_cannot_establish_continuity(self):
        actual = copy.deepcopy(self.variants["location-keys"])
        before = copy.deepcopy(actual)
        for root in (before, actual):
            for element in root.findall("COLLECTION/TRACK"):
                element.attrib.pop("TrackID")
        self.assertFails(self.compare(actual, before=before), "identity")

    def test_duplicate_collection_locations_are_not_collapsed(self):
        actual = copy.deepcopy(self.before)
        duplicate = copy.deepcopy(harness.track(actual, "901"))
        duplicate.set("TrackID", "3333")
        duplicate.set("Location", duplicate.get("Location").replace("%20", " "))
        actual.find("COLLECTION").append(duplicate)
        harness.update_counts(actual)
        self.assertFails(self.compare(actual), "structure")

    def test_duplicate_track_ids_are_not_collapsed(self):
        actual = copy.deepcopy(self.before)
        harness.track(actual, "902").set("TrackID", "901")
        self.assertFails(self.compare(actual), "structure")

    def test_equal_titles_do_not_merge_different_files(self):
        expected = copy.deepcopy(self.seed)
        harness.track(expected, "202").set("Name", "Grid & Cue")
        actual = self.native(expected)
        self.assertEqual(self.compare(actual, expected=expected)["status"], "pass")

    def test_moved_media_path_fails_without_guessing_by_id_or_title(self):
        actual = copy.deepcopy(self.before)
        harness.track(actual, "901").set("Location", "file://localhost/unrelated/grid%20and%20cue.wav")
        self.assertFails(self.compare(actual), "identity")

    def test_all_grid_segments_are_checked(self):
        actual = copy.deepcopy(self.before)
        first = harness.track(actual, "901")
        first.remove(first.findall("TEMPO")[1])
        self.assertFails(self.compare(actual), "grids")

    def test_grid_meter_and_bar_beat_are_checked(self):
        for attribute, value in (("Metro", "3/4"), ("Battito", "2"), ("Bpm", "126.5"), ("Inizio", "16.25")):
            with self.subTest(attribute=attribute):
                actual = copy.deepcopy(self.before)
                harness.track(actual, "901").findall("TEMPO")[1].set(attribute, value)
                self.assertFails(self.compare(actual), "grids")

    def test_average_bpm_is_not_a_substitute_for_the_grid(self):
        actual = copy.deepcopy(self.before)
        harness.track(actual, "901").set("AverageBpm", "124")
        self.assertFails(self.compare(actual), "grids")

    def test_timing_tolerance_has_an_explicit_boundary(self):
        for delta, expected in ((0.0009, "pass"), (0.0011, "fail")):
            with self.subTest(delta=delta):
                actual = copy.deepcopy(self.before)
                harness.track(actual, "901").find("TEMPO").set("Inizio", str(0.125 + delta))
                self.assertEqual(self.compare(actual)["status"], expected)

    def test_bpm_tolerance_has_an_explicit_boundary(self):
        for delta, expected in ((0.009, "pass"), (0.011, "fail")):
            with self.subTest(delta=delta):
                actual = copy.deepcopy(self.before)
                harness.track(actual, "901").find("TEMPO").set("Bpm", str(120 + delta))
                self.assertEqual(self.compare(actual)["status"], expected)

    def test_nonfinite_or_excessive_tolerances_cannot_make_diffs_pass(self):
        for options in (
            {"time_tolerance": float("nan")},
            {"time_tolerance": float("inf")},
            {"time_tolerance": -0.1},
            {"time_tolerance": 1},
            {"bpm_tolerance": float("nan")},
            {"bpm_tolerance": 1},
        ):
            with self.subTest(options=options), self.assertRaises(harness.HarnessError):
                self.compare(self.before, **options)

    def test_memory_cues_are_not_keyed_only_by_minus_one(self):
        actual = copy.deepcopy(self.before)
        first = harness.track(actual, "901")
        first.remove(first.find("./POSITION_MARK[@Name='Memory cue retained']"))
        self.assertFails(self.compare(actual), "memory_cues")

    def test_hot_and_memory_cues_are_not_interchangeable(self):
        actual = copy.deepcopy(self.before)
        harness.track(actual, "901").find("./POSITION_MARK[@Num='0']").set("Num", "-1")
        self.assertFails(self.compare(actual), "hot_cues")
        self.assertFails(self.compare(actual), "memory_cues")

    def test_loop_ends_are_checked_for_both_loop_kinds(self):
        for slot, category in (("-1", "memory_loops"), ("1", "hot_loops")):
            with self.subTest(slot=slot):
                actual = copy.deepcopy(self.before)
                mark = harness.track(actual, "901").find("./POSITION_MARK[@Type='4'][@Num='" + slot + "']")
                mark.set("End", str(float(mark.get("End")) + 0.5))
                self.assertFails(self.compare(actual), category)

    def test_cue_name_and_slot_changes_fail(self):
        for attribute, value in (("Name", "wrong name"), ("Num", "7")):
            with self.subTest(attribute=attribute):
                actual = copy.deepcopy(self.before)
                harness.track(actual, "901").find("./POSITION_MARK[@Num='0']").set(attribute, value)
                self.assertFails(self.compare(actual), "hot_cues")

    def test_every_clear_detects_retained_data(self):
        categories = {
            "clear-hot-cue": "hot_cues",
            "clear-memory-cue": "memory_cues",
            "clear-memory-loop": "memory_loops",
            "clear-hot-loop": "hot_loops",
            "clear-all-marks": "hot_cues",
            "clear-grid": "grids",
            "playlist-clear": "playlists",
        }
        for name, category in categories.items():
            with self.subTest(case=name):
                self.assertFails(self.compare(self.before, expected=self.variants[name]), category)

    def test_selective_clear_preserves_other_memory_cues_and_control_track(self):
        expected = self.variants["clear-memory-cue"]
        actual = self.native(expected)
        first = harness.track(actual, "901")
        first.remove(first.find("./POSITION_MARK[@Name='Memory cue retained']"))
        self.assertFails(self.compare(actual, expected=expected), "memory_cues")
        actual = self.native(expected)
        second = harness.track(actual, "902")
        second.remove(second.find("POSITION_MARK"))
        self.assertFails(self.compare(actual, expected=expected), "hot_cues")

    def test_duplicate_memory_marks_fail_even_if_all_values_match(self):
        actual = copy.deepcopy(self.before)
        first = harness.track(actual, "901")
        first.append(copy.deepcopy(first.find("./POSITION_MARK[@Name='Memory cue retained']")))
        self.assertFails(self.compare(actual), "memory_cues")

    def test_mark_matching_uses_a_multiset_without_greedy_pairing(self):
        def cue(start):
            return {"type": 0, "slot": -1, "name": "same", "start": start, "end": None}
        self.assertTrue(harness.matching_marks([cue(1.000), cue(1.002)], [cue(1.001), cue(0.999)], 0.001))
        self.assertFalse(harness.matching_marks([cue(1.000), cue(1.002)], [cue(1.001)], 0.001))

    def test_playlist_order_is_significant(self):
        actual = copy.deepcopy(self.before)
        harness.playlist(actual)[:] = list(reversed(list(harness.playlist(actual))))
        self.assertFails(self.compare(actual), "playlists")

    def test_duplicate_playlist_members_are_not_reduced_to_a_set(self):
        actual = copy.deepcopy(self.before)
        node = harness.playlist(actual)
        node.append(copy.deepcopy(node.find("TRACK")))
        harness.update_counts(actual)
        self.assertFails(self.compare(actual), "playlists")

    def test_folder_placement_and_empty_playlist_survival_are_checked(self):
        actual = self.native(self.variants["playlist-clear"])
        folder = actual.find(".//NODE[@Name='Sync Fixtures']")
        folder.remove(harness.playlist(actual))
        harness.update_counts(actual)
        self.assertFails(self.compare(actual, expected=self.variants["playlist-clear"]), "playlists")
        actual = copy.deepcopy(self.before)
        actual.find(".//NODE[@Name='Keep & Check']").set("Name", "Wrong folder")
        self.assertFails(self.compare(actual), "playlists")

    def test_duplicate_sibling_names_and_dangling_references_fail(self):
        actual = copy.deepcopy(self.before)
        folder = actual.find(".//NODE[@Name='Sync Fixtures']")
        folder.append(copy.deepcopy(harness.playlist(actual)))
        harness.update_counts(actual)
        self.assertFails(self.compare(actual), "structure")
        actual = copy.deepcopy(self.before)
        harness.playlist(actual).find("TRACK").set("Key", "999999")
        self.assertFails(self.compare(actual), "structure")

    def test_location_key_playlists_resolve_encoded_paths(self):
        expected = self.variants["location-keys"]
        actual = self.native(expected)
        for element in actual.findall(".//NODE/TRACK"):
            element.set("Key", element.get("Key").replace("file://localhost", "file://"))
        self.assertEqual(self.compare(actual, expected=expected)["status"], "pass")

    def test_metadata_sentinels_detect_unrelated_changes(self):
        for attribute in harness.METADATA:
            with self.subTest(attribute=attribute):
                actual = copy.deepcopy(self.before)
                harness.track(actual, "901").set(attribute, "0" if attribute == "Rating" else "changed")
                self.assertFails(self.compare(actual), "metadata")

    def test_serialisation_and_nonsemantic_element_order_do_not_fail(self):
        actual = copy.deepcopy(self.before)
        collection = actual.find("COLLECTION")
        collection[:] = list(reversed(list(collection)))
        for element in collection:
            element[:] = list(reversed(list(element)))
            element.attrib = dict(reversed(list(element.attrib.items())))
            element.set("DateAdded", "2026-12-10")
            element.set("PlayCount", "42")
        reparsed = ET.fromstring(harness.xml_text(actual))
        self.assertEqual(self.compare(reparsed)["status"], "pass")

    def test_invalid_numbers_loops_slots_and_counts_are_rejected(self):
        changes = (
            ("./COLLECTION/TRACK/TEMPO", "Bpm", "NaN"),
            ("./COLLECTION/TRACK/TEMPO", "Bpm", "0"),
            ("./COLLECTION/TRACK/TEMPO", "Inizio", "-1"),
            ("./COLLECTION/TRACK/TEMPO", "Inizio", "inf"),
            ("./COLLECTION/TRACK/TEMPO", "Battito", "5"),
            ("./COLLECTION/TRACK/POSITION_MARK[@Type='4']", "End", "1"),
            ("./COLLECTION/TRACK/POSITION_MARK", "Num", "-2"),
            ("./COLLECTION", "Entries", "3"),
            (".//NODE[@Type='1']", "Entries", "3"),
            (".//NODE[@Name='ROOT']", "Count", "0"),
        )
        for xpath, attribute, value in changes:
            with self.subTest(xpath=xpath, attribute=attribute):
                actual = copy.deepcopy(self.before)
                actual.find(xpath).set(attribute, value)
                self.assertFails(self.compare(actual), "structure")

    def test_duplicate_hot_slots_and_grid_starts_are_rejected(self):
        for xpath in ("TEMPO", "POSITION_MARK[@Num='0']"):
            with self.subTest(xpath=xpath):
                actual = copy.deepcopy(self.before)
                first = harness.track(actual, "901")
                first.append(copy.deepcopy(first.find(xpath)))
                self.assertFails(self.compare(actual), "structure")


class LocationTests(unittest.TestCase):
    def test_decode_once_and_preserve_plus_percent_hash_and_unicode(self):
        url = "file://localhost/disposable/second%20+%20caf%C3%A9%20%232%20%25.wav"
        self.assertEqual(harness.location_key(url), "/disposable/second + café #2 %.wav")
        self.assertEqual(harness.location_key("file:///disposable/%2520.wav"), "/disposable/%20.wav")
        self.assertNotEqual(harness.location_key("file:///disposable/a+b.wav"), harness.location_key("file:///disposable/a%20b.wav"))

    def test_unicode_composition_and_local_url_spelling_are_equivalent(self):
        left = harness.location_key("file://localhost/disposable/café.wav")
        right = harness.location_key("file:///disposable/" + unicodedata.normalize("NFD", "café.wav"))
        self.assertEqual(left, right)

    def test_remote_relative_and_invalid_urls_fail(self):
        for url in ("https://example.test/a.wav", "file://server/a.wav", "file:relative.wav", "file:///a#b.wav", "file:///a?b.wav", "file:///a%ZZ.wav", "file:///a%FF.wav", "file:///a%00.wav"):
            with self.subTest(url=url), self.assertRaises(harness.HarnessError):
                harness.location_key(url)


class SandboxTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.parent = Path(self.temporary.name).resolve()
        self.source_hash = harness.sha256(harness.FIXTURE)
        self.root = harness.prepare(self.parent / "suite + café #1")

    def exports(self, case="seed"):
        document = harness.read_xml(self.root / "xml" / (case + ".xml"))
        before = self.root / "exports/before.xml"
        actual = self.root / "exports/actual.xml"
        harness.write_new(before, harness.xml_text(document))
        harness.write_new(actual, harness.xml_text(document))
        return actual, before

    def test_audio_is_disposable_pcm_with_audible_mono_safe_clicks(self):
        _, manifest = harness.load_sandbox(self.root)
        for entry in manifest["audio"]:
            with self.subTest(file=entry["path"]), wave.open(str(self.root / entry["path"]), "rb") as audio:
                self.assertEqual((audio.getnchannels(), audio.getsampwidth(), audio.getframerate(), audio.getnframes()), (2, 2, 44100, 32 * 44100))
                frames = audio.readframes(44100)
                samples = struct.unpack("<" + "h" * (len(frames) // 2), frames)
                self.assertGreater(max(samples), 100)
                self.assertLessEqual(max(abs(sample) for sample in samples), 1500)
                self.assertEqual(samples[::2], samples[1::2])
        self.assertEqual(harness.sha256(harness.FIXTURE), self.source_hash)

    def test_repeated_generation_has_identical_audio_and_fresh_paths(self):
        second = harness.prepare(self.parent / "second")
        _, first_manifest = harness.load_sandbox(self.root)
        _, second_manifest = harness.load_sandbox(second)
        self.assertEqual([entry["sha256"] for entry in first_manifest["audio"]], [entry["sha256"] for entry in second_manifest["audio"]])
        self.assertNotEqual(first_manifest["cases"]["seed"]["sha256"], second_manifest["cases"]["seed"]["sha256"])
        self.assertEqual(second_manifest["interoperability"], "not_run")
        self.assertEqual(second_manifest["cases"]["rekordbox-edit"]["role"], "reverse_direction_oracle")

    def test_existing_directories_and_symlink_parents_are_refused(self):
        sentinel = self.root / "sentinel"
        sentinel.write_text("preserve", encoding="utf-8")
        with self.assertRaises(harness.HarnessError):
            harness.prepare(self.root)
        self.assertEqual(sentinel.read_text(encoding="utf-8"), "preserve")
        link = self.parent / "link"
        link.symlink_to(self.root, target_is_directory=True)
        with self.assertRaises(harness.HarnessError):
            harness.prepare(link / "new")
        self.assertFalse((self.root / "new").exists())

    def test_comparison_writes_a_traceable_report_without_mutating_inputs(self):
        actual, before = self.exports()
        original_hashes = {path: harness.sha256(path) for path in self.root.rglob("*") if path.is_file()}
        report, path = harness.compare_exports(self.root, "seed", actual, before, "seed.json")
        self.assertEqual(report["status"], "pass")
        self.assertEqual(report["automatic_sync"], "not_tested")
        self.assertIn("not established", report["evidence"])
        self.assertEqual(json.loads(path.read_text(encoding="utf-8")), report)
        self.assertEqual(report["inputs"]["actual"]["sha256"], harness.sha256(actual))
        for path, digest in original_hashes.items():
            self.assertEqual(harness.sha256(path), digest)

    def test_reports_are_never_overwritten(self):
        actual, before = self.exports()
        _, report_path = harness.compare_exports(self.root, "seed", actual, before, "fixed.json")
        digest = harness.sha256(report_path)
        with self.assertRaises(FileExistsError):
            harness.compare_exports(self.root, "seed", actual, before, "fixed.json")
        self.assertEqual(harness.sha256(report_path), digest)

    def test_report_hashes_the_bytes_that_were_compared(self):
        actual, before = self.exports()
        digest = harness.sha256(actual)
        read = harness.read_xml_with_digest

        def replace_after_read(path):
            result = read(path)
            if Path(path) == actual:
                document = copy.deepcopy(result[0])
                harness.track(document, "101").find("TEMPO").set("Bpm", "140")
                actual.write_text(harness.xml_text(document), encoding="utf-8")
            return result

        with patch.object(harness, "read_xml_with_digest", side_effect=replace_after_read):
            report, _ = harness.compare_exports(self.root, "seed", actual, before)
        self.assertEqual(report["status"], "pass")
        self.assertEqual(report["inputs"]["actual"]["sha256"], digest)
        self.assertNotEqual(report["inputs"]["actual"]["sha256"], harness.sha256(actual))
        self.assertEqual(harness.compare_exports(self.root, "seed", actual, before)[0]["status"], "fail")

    def test_exports_and_reports_cannot_escape_the_sandbox(self):
        actual, before = self.exports()
        outside = self.parent / "outside.xml"
        outside.write_bytes(actual.read_bytes())
        for candidate in (outside, self.root / "xml/seed.xml"):
            with self.subTest(candidate=candidate), self.assertRaises(harness.HarnessError):
                harness.compare_exports(self.root, "seed", candidate, before)
        for name in ("../escape.json", "/escape.json", "wrong.txt"):
            with self.subTest(name=name), self.assertRaises(harness.HarnessError):
                harness.compare_exports(self.root, "seed", actual, before, name)
        link = self.root / "exports/link.xml"
        link.symlink_to(outside)
        with self.assertRaises(harness.HarnessError):
            harness.compare_exports(self.root, "seed", link, before)

    def test_same_file_or_hardlink_cannot_be_both_exports(self):
        actual, before = self.exports()
        with self.assertRaises(harness.HarnessError):
            harness.compare_exports(self.root, "seed", actual, actual)
        linked = self.root / "exports/hardlink.xml"
        os.link(actual, linked)
        with self.assertRaises(harness.HarnessError):
            harness.compare_exports(self.root, "seed", actual, linked)

    def test_changed_generated_xml_and_audio_fail_integrity(self):
        for relative in ("xml/seed.xml", "audio/GenErik Sync/grid and cue.wav"):
            with self.subTest(relative=relative):
                path = self.root / relative
                content = path.read_bytes()
                path.write_bytes(content + b"\n")
                with self.assertRaises(harness.HarnessError):
                    harness.load_sandbox(self.root)
                path.write_bytes(content)

    def test_moved_or_unmarked_sandboxes_fail(self):
        with self.assertRaises(OSError):
            harness.load_sandbox(self.parent)
        moved = self.parent / "moved"
        self.root.rename(moved)
        with self.assertRaises(harness.HarnessError):
            harness.load_sandbox(moved)

    def test_dtd_entities_and_non_utf8_xml_are_rejected(self):
        invalid = (
            b'<!DOCTYPE DJ_PLAYLISTS [<!ENTITY x "unsafe">]><DJ_PLAYLISTS>&x;</DJ_PLAYLISTS>',
            b"<DJ_PLAYLISTS>\xff</DJ_PLAYLISTS>",
            "<DJ_PLAYLISTS/>".encode("utf-16"),
            b"<DJ_PLAYLISTS>",
        )
        path = self.root / "exports/invalid.xml"
        for content in invalid:
            with self.subTest(content=content):
                path.write_bytes(content)
                with self.assertRaises(harness.HarnessError):
                    harness.read_xml(path)

    def test_hot_cue_probe_moves_only_a_and_requires_a_separate_matching_export(self):
        actual, before = self.exports()
        baseline = harness.read_xml(before)
        baseline_hash = harness.sha256(before)
        expected, report = harness.hot_cue_probe(self.root, before, 101, 2625)
        self.assertIsNone(report)
        edited = harness.read_xml(expected)
        mark = harness.track(edited, "101").find("./POSITION_MARK[@Num='0']")
        self.assertEqual(mark.get("Start"), "2.625")
        mark.set("Start", harness.track(baseline, "101").find("./POSITION_MARK[@Num='0']").get("Start"))
        self.assertEqual(harness.xml_text(edited), harness.xml_text(baseline))
        self.assertEqual(harness.sha256(before), baseline_hash)

        _, report = harness.hot_cue_probe(self.root, before, 101, 2625, actual)
        self.assertEqual(report["status"], "fail")
        actual.write_bytes(expected.read_bytes())
        receipt, report = harness.hot_cue_probe(self.root, before, 101, 2625, actual)
        self.assertEqual(report["status"], "pass")
        self.assertEqual(report["inputs"]["before"]["sha256"], baseline_hash)
        self.assertEqual(report["inputs"]["expected"]["sha256"], harness.sha256(expected))
        self.assertTrue(receipt.is_file())
        different_version = harness.read_xml(actual)
        different_version.find("PRODUCT").set("Version", "other")
        actual.write_text(harness.xml_text(different_version), encoding="utf-8")
        _, report = harness.hot_cue_probe(self.root, before, 101, 2625, actual)
        self.assertEqual(report["status"], "fail")
        with self.assertRaisesRegex(harness.HarnessError, "Staged XML"):
            harness.hot_cue_probe(self.root, before, 101, 2750, actual)
        with self.assertRaises(FileExistsError):
            harness.hot_cue_probe(self.root, before, 101, 2625)

    def test_hot_cue_probe_rejects_media_outside_fixture(self):
        _, before = self.exports()
        document = harness.read_xml(before)
        harness.track(document, "101").set("Location", "file:///outside.wav")
        before.write_text(harness.xml_text(document), encoding="utf-8")
        with self.assertRaisesRegex(harness.HarnessError, "sandbox audio"):
            harness.hot_cue_probe(self.root, before, 101, 2625)
        self.assertFalse((self.root / "xml/hot-cue-probe.xml").exists())

    def test_cli_returns_success_difference_and_input_error_codes(self):
        actual, before = self.exports()
        args = ["compare", "--sandbox", str(self.root), "--case", "seed", "--actual", "exports/actual.xml", "--before", "exports/before.xml"]
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(harness.main(args), 0)
            document = harness.read_xml(actual)
            harness.track(document, "101").find("TEMPO").set("Bpm", "140")
            actual.write_text(harness.xml_text(document), encoding="utf-8")
            self.assertEqual(harness.main(args), 1)
            actual.write_text("invalid", encoding="utf-8")
            self.assertEqual(harness.main(args), 2)

    def test_no_subprocess_database_or_network_actions_are_used(self):
        with patch("subprocess.Popen", side_effect=AssertionError("Unexpected process")), patch("sqlite3.connect", side_effect=AssertionError("Unexpected database")), patch("socket.create_connection", side_effect=AssertionError("Unexpected network")):
            fresh = harness.prepare(self.parent / "no-external-actions")
            self.assertTrue((fresh / harness.MARKER).is_file())
            actual, before = self.exports()
            self.assertEqual(harness.compare_exports(self.root, "seed", actual, before)[0]["status"], "pass")


if __name__ == "__main__":
    unittest.main()
