import json
from pathlib import Path
import plistlib
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import ipad_test


class DistributionTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.local = self.root / "TestBuilds/ipad"
        self.records = self.root / "docs/testing/builds"
        self.archive = self.local / "145/GenErikDJ.xcarchive"
        self.archive.mkdir(parents=True)
        (self.archive / "evidence").write_text("signed archive")
        self.app = self.archive / "Products/Applications/GenErikDJ.app"
        self.app.mkdir(parents=True)
        (self.app / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": ipad_test.BUNDLE, "CFBundleVersion": "145",
        }))
        for name, value in [("ROOT", self.root), ("LOCAL", self.local), ("RECORDS", self.records)]:
            active = patch.object(ipad_test, name, value)
            active.start()
            self.addCleanup(active.stop)
        self.record = dict(build=145, archive=str(self.archive.relative_to(self.root)),
                           archiveSHA256=ipad_test.digest(self.archive.rglob("*"), self.archive), state="archived")
        ipad_test.write(self.records / "145.json", self.record)

    def test_export_failure_retains_archive_and_attempt_history(self):
        with patch.object(ipad_test, "run", side_effect=subprocess.CalledProcessError(1, "xcodebuild")):
            for _ in range(2):
                with self.assertRaises(subprocess.CalledProcessError):
                    ipad_test.export_testflight({"team": "TEAM"}, 145)
        saved = json.loads((self.records / "145.json").read_text())
        self.assertEqual(saved["state"], "export-failed")
        self.assertEqual(len(saved["distributionAttempts"]), 2)
        self.assertNotEqual(saved["distributionAttempts"][0]["log"], saved["distributionAttempts"][1]["log"])
        self.assertEqual(ipad_test.digest(self.archive.rglob("*"), self.archive), self.record["archiveSHA256"])

    def test_export_keeps_build_number_and_uses_production_cloudkit(self):
        def export(args, **kwargs):
            self.assertTrue(kwargs["env"]["PATH"].startswith("/usr/bin:/bin:/usr/sbin:/sbin:"))
            destination = Path(args[args.index("-exportPath") + 1])
            destination.mkdir()
            (destination / "GenErikDJ.ipa").write_bytes(b"test package")
        with patch.object(ipad_test, "run", side_effect=export):
            ipad_test.export_testflight({"team": "TEAM"}, 145)
        options = plistlib.loads((self.archive.parent / "export-1.plist").read_bytes())
        self.assertFalse(options["manageAppVersionAndBuildNumber"])
        self.assertEqual(options["iCloudContainerEnvironment"], "Production")
        self.assertEqual(options["destination"], "export")
        self.assertEqual(json.loads((self.records / "145.json").read_text())["state"], "exported")

    def test_changed_archive_stops_before_export(self):
        (self.archive / "evidence").write_text("changed")
        with patch.object(ipad_test, "run") as run:
            with self.assertRaises(ValueError):
                ipad_test.export_testflight({"team": "TEAM"}, 145)
            run.assert_not_called()

    def test_developer_access_stops_export_and_upload(self):
        value = plistlib.loads((self.app / "Info.plist").read_bytes())
        value["GenErikDeveloperAccess"] = "YES"
        (self.app / "Info.plist").write_bytes(plistlib.dumps(value))
        self.record["archiveSHA256"] = ipad_test.digest(self.archive.rglob("*"), self.archive)
        ipad_test.write(self.records / "145.json", self.record)
        for upload in (False, True):
            with self.subTest(upload=upload), patch.object(ipad_test, "run") as run:
                with self.assertRaisesRegex(ValueError, "Developer access"):
                    ipad_test.export_testflight({"team": "TEAM"}, 145, upload=upload)
                run.assert_not_called()

    def test_release_requires_clean_main(self):
        for branch, dirty in [("feature/change\n", ""), ("main\n", " M source.swift")]:
            with patch.object(ipad_test.subprocess, "check_output", side_effect=[branch, dirty]):
                with self.assertRaises(ValueError):
                    ipad_test.release_source()

    def test_release_source_preserves_local_evidence_and_rejects_untracked_build_inputs(self):
        repo = self.root / "repo"
        source = repo / "Replica" / "Package.swift"
        source.parent.mkdir(parents=True)
        source.write_text("committed package")

        def git(*args):
            return subprocess.check_output(["git", *args], cwd=repo, text=True).strip()

        git("init", "--quiet", "-b", "main")
        git("add", "--", "Replica")
        git("-c", "user.name=Release test", "-c", "user.email=release-test@example.invalid",
            "-c", "commit.gpgsign=false", "commit", "--quiet", "-m", "Commit the package")
        evidence = repo / "GenErik DJ Analysis" / "reference.txt"
        evidence.parent.mkdir()
        evidence.write_text("local reference evidence")

        with patch.object(ipad_test, "ROOT", repo):
            self.assertEqual(ipad_test.release_source(), git("rev-parse", "HEAD"))
            self.assertEqual(evidence.read_text(), "local reference evidence")
            for relative_path in ("Replica/Sources/Extra.swift", "tools/extra.py"):
                with self.subTest(path=relative_path):
                    untracked = repo / relative_path
                    untracked.parent.mkdir(parents=True, exist_ok=True)
                    untracked.write_text("untracked build input")
                    try:
                        with self.assertRaisesRegex(ValueError, "untracked build inputs"):
                            ipad_test.release_source()
                    finally:
                        untracked.unlink()

    def test_history_keeps_full_notes_and_only_includes_signed_test_builds(self):
        def record(number, **overrides):
            value = dict(build=number, notes=f"Build {number}", developerAccess=True,
                         sourceCommit="source", appSHA256="signed")
            value.update(overrides)
            ipad_test.write(self.records / f"{number}.json", value)

        record(98, notes="First line.\nSecond line with café.")
        record(100)
        record(101, appSHA256=None)
        record(102, distribution="iOS App Store")
        record(103, developerAccess=False)
        record(104, sourceCommit=None)
        record(105, notes=" \n")
        record(200)
        self.assertEqual(ipad_test.test_build_notes(106, "Current build.\nRead every line."), [
            dict(build=106, notes="Current build.\nRead every line."),
            dict(build=100, notes="Build 100"),
            dict(build=98, notes="First line.\nSecond line with café."),
        ])

    def test_test_build_archive_keeps_only_matching_debug_symbols(self):
        products = self.root / "Build Products"
        app = products / "GenErikDJ.app"
        app.mkdir(parents=True)
        symbols = products / "GenErikDJ.app.dSYM"
        executable = app / "GenErikDJ"
        executable.write_bytes(b"signed app")
        app_uuid = "7008FEBD-2D58-3120-81B6-90226B742C6A"
        for build, symbol_uuid in [(146, None), (147, "7B6832B0-010B-3AD4-A4E1-FC98096E7DB8"),
                                   (148, app_uuid), (149, app_uuid)]:
            with self.subTest(build=build):
                (app / "Info.plist").write_bytes(plistlib.dumps({
                    "CFBundleIdentifier": ipad_test.BUNDLE, "CFBundleVersion": str(build),
                    "CFBundleExecutable": executable.name,
                }))
                if symbol_uuid:
                    symbols.mkdir(exist_ok=True)
                    (symbols / "debug-info").write_bytes(b"debug info")

                def dwarfdump(args, **kwargs):
                    path = Path(args[-1])
                    if build == 149:
                        raise subprocess.CalledProcessError(1, args[:3])
                    uuid = symbol_uuid if path.name == symbols.name else app_uuid
                    return f"UUID: {uuid} (arm64) {path}\n"

                with patch.object(ipad_test.subprocess, "check_output", side_effect=dwarfdump):
                    ipad_test.archive(app, {})
                saved = json.loads((self.records / f"{build}.json").read_text())
                target = self.local / str(build) / symbols.name
                self.assertEqual(saved["state"], "ready")
                if build == 148:
                    self.assertEqual((target / "debug-info").read_bytes(), b"debug info")
                    self.assertEqual(saved["debugSymbols"], {
                        "path": str(target.relative_to(self.root)),
                        "sha256": ipad_test.digest(target.rglob("*"), target),
                        "uuids": {"arm64": app_uuid},
                    })
                else:
                    self.assertFalse(target.exists())
                    self.assertNotIn("debugSymbols", saved)
                    self.assertEqual([path.name for path in target.parent.iterdir()], [app.name])


if __name__ == "__main__":
    unittest.main()
