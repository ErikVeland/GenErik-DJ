#!/usr/bin/env python3
"""Build once, install the saved iPad app, then leave testing to Erik."""
import argparse
import base64
from datetime import datetime, timezone
import fcntl
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT / "TestBuilds/ipad"
RECORDS = ROOT / "docs/testing/builds"
CACHE = ROOT / ".build-ipad"
BUNDLE = "org.generikdj.replica.audiocheck"


def run(args, **kwargs):
    return subprocess.run(args, cwd=ROOT, check=True, **kwargs)


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps(value, indent=2) + "\n")
    temporary.replace(path)


def digest(paths, base):
    result = hashlib.sha256()
    for path in sorted(paths):
        if path.is_file() and not any(p in {"xcuserdata", "project.xcworkspace"} for p in path.parts) and path.name != ".DS_Store":
            result.update(path.relative_to(base).as_posix().encode() + b"\0")
            result.update(hashlib.sha256(path.read_bytes()).digest())
    return result.hexdigest()


def source_identity():
    paths = [ROOT / "Replica/Package.swift", ROOT / "Replica/THIRD_PARTY_NOTICES.txt"]
    for folder in ["Replica/Sources", "Replica/iPad"]:
        paths.extend((ROOT / folder).rglob("*"))
    return digest(paths, ROOT)


def info(app):
    with (app / "Info.plist").open("rb") as stream:
        value = plistlib.load(stream)
    if value["CFBundleIdentifier"] != BUNDLE:
        raise ValueError("This is not the expected GenErik DJ app. Installation stopped.")
    return value


def binary_uuids(path):
    output = subprocess.check_output(["xcrun", "dwarfdump", "--uuid", str(path)], cwd=ROOT, text=True)
    return {architecture: uuid for uuid, architecture in re.findall(
        r"^UUID: ([0-9A-Fa-f-]{36}) \(([^)]+)\)", output, re.MULTILINE)}


def archive_debug_symbols(app, symbols):
    if not symbols.is_dir():
        return None
    target = app.parent / symbols.name
    try:
        with tempfile.TemporaryDirectory(dir=app.parent) as temporary:
            staged = Path(temporary) / target.name
            run(["ditto", str(symbols), str(staged)])
            uuids = binary_uuids(app / info(app)["CFBundleExecutable"])
            if not uuids or binary_uuids(staged) != uuids:
                print(f"Debug symbols do not match {app.name}.", file=sys.stderr)
                return None
            checksum = digest(staged.rglob("*"), staged)
            staged.rename(target)
    except (OSError, subprocess.CalledProcessError) as error:
        print(f"Cannot save debug symbols. {error}", file=sys.stderr)
        return None
    return {"path": str(target.relative_to(ROOT)), "sha256": checksum, "uuids": uuids}


def archive(app, record):
    number = int(info(app)["CFBundleVersion"])
    target = LOCAL / str(number) / "GenErikDJ.app"
    if target.parent.exists() or (RECORDS / f"{number}.json").exists():
        raise ValueError(f"Build {number} already exists. Do not overwrite it.")
    target.parent.mkdir(parents=True)
    run(["ditto", str(app), str(target)])
    record.update(build=number, app=str(target.relative_to(ROOT)),
                  appSHA256=digest(target.rglob("*"), target), state="ready",
                  createdUTC=datetime.now(timezone.utc).isoformat())
    symbols = archive_debug_symbols(target, app.with_name(app.name + ".dSYM"))
    if symbols is not None:
        record["debugSymbols"] = symbols
    write(RECORDS / f"{number}.json", record)


def test_build_notes(number, notes):
    entries = [{"build": number, "notes": notes}]
    for path in RECORDS.glob("*.json"):
        if not path.stem.isdigit() or int(path.stem) >= number:
            continue
        record = json.loads(path.read_text())
        build_notes = record.get("notes")
        if (record.get("developerAccess") is True and not record.get("distribution")
                and record.get("sourceCommit") and record.get("appSHA256")
                and isinstance(build_notes, str) and build_notes.strip()):
            entries.append({"build": int(path.stem), "notes": build_notes})
    return sorted(entries, key=lambda entry: entry["build"], reverse=True)


def build(config, notes):
    from prepare_vocal_model import prepare
    from check_ipad_runtime import verify_embedded_frameworks
    from check_analysis_model_bundle import verify_analysis_models
    from check_native_engine_bundle import verify as verify_native_engine
    prepare()
    verify_analysis_models()
    app = CACHE / "Build/Products/Release-iphoneos/GenErikDJ.app"
    last = int(info(app)["CFBundleVersion"]) if app.exists() else 44
    if app.exists() and not (RECORDS / f"{last}.json").exists() and not (LOCAL / str(last)).exists():
        archive(app, {"notes": "Previous local build retained. Source identity unverified.", "sourceCommit": None})
    numbers = [int(p.stem) for p in RECORDS.glob("*.json") if p.stem.isdigit()]
    numbers += [int(p.name) for p in LOCAL.iterdir() if p.is_dir() and p.name.isdigit()]
    number = max([last, 44, *numbers]) + 1
    history = base64.b64encode(json.dumps(test_build_notes(number, notes), ensure_ascii=False).encode()).decode()
    before = source_identity()
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    dirty = subprocess.check_output(["git", "status", "--porcelain", "--", "Replica/Sources", "Replica/iPad", "Replica/Package.swift"], cwd=ROOT, text=True).strip()
    log = LOCAL / f"build-{number}.log"
    started = time.monotonic()
    print(f"Building iPad test {number}…", flush=True)
    with log.open("w") as output:
        try:
            run(["xcodebuild", "-quiet", "-project", "Replica/iPad/GenErikDJ.xcodeproj",
                 "-scheme", "GenErikDJ", "-configuration", "Release",
                 "-destination", "generic/platform=iOS", "-derivedDataPath", str(CACHE),
                 "-jobs", "2", f"PRODUCT_BUNDLE_IDENTIFIER={BUNDLE}",
                 f"CURRENT_PROJECT_VERSION={number}", f"DEVELOPMENT_TEAM={config['team']}",
                 "CODE_SIGN_STYLE=Automatic", "INFOPLIST_KEY_CFBundleDisplayName=GenErik DJ",
                 "GENERIK_DEVELOPER_ACCESS=YES", "GENERIK_APP_INFO_PLIST=Info.plist",
                 f"GENERIK_TEST_BUILD_NOTES={history}",
                 f"GENERIK_FOUR_DECK_TRIAL={'YES' if config.get('four_deck_trial') else 'NO'}",
                 "TARGETED_DEVICE_FAMILY=1,2", "build"], stdout=output, stderr=subprocess.STDOUT)
        except subprocess.CalledProcessError:
            print(f"Build failed. See {log}", flush=True)
            raise
    app_info = info(app)
    if before != source_identity() or int(app_info["CFBundleVersion"]) != number:
        raise ValueError("Source or build identity changed. Installation stopped.")
    if (app_info.get("GenErikFourDeckTrial") == "YES") != bool(config.get("four_deck_trial")):
        raise ValueError("The signed app does not match the requested four-deck trial setting.")
    if app_info.get("GenErikDeveloperAccess") != "YES":
        raise ValueError("Developer access is missing. Installation stopped.")
    if app_info.get("GenErikTestBuildNotes") != history:
        raise ValueError("The signed app is missing the current test build history.")
    verify_analysis_models(app)
    verify_native_engine(app)
    frameworks = verify_embedded_frameworks(app)
    print(f"Runtime search paths resolve {frameworks} embedded framework(s).", flush=True)
    run(["codesign", "--verify", "--deep", "--strict", str(app)])
    archive(app, {"notes": notes, "sourceCommit": commit, "sourceSHA256": before,
                  "developerAccess": True,
                  "uncommittedAppChanges": dirty, "buildSeconds": round(time.monotonic() - started, 2),
                  "checks": "Runtime framework paths and signing passed. Erik performs acceptance testing.",
                  "feedback": [], "log": str(log.relative_to(ROOT))})
    print(f"Build {number} ready.", flush=True)
    return number


def deploy(config, number):
    from check_ipad_runtime import verify_embedded_frameworks
    path = RECORDS / f"{number}.json"
    record = json.loads(path.read_text())
    app = ROOT / record["app"]
    if int(info(app)["CFBundleVersion"]) != number or digest(app.rglob("*"), app) != record["appSHA256"]:
        raise ValueError("The saved app changed. Installation stopped.")
    verify_embedded_frameworks(app)
    run(["codesign", "--verify", "--deep", "--strict", str(app)])
    install_timeout = config.get("install_timeout", 20)
    run(["xcrun", "devicectl", "--timeout", str(install_timeout), "device", "install", "app",
         "--device", config["device"], str(app)], timeout=install_timeout + 5)
    record.update(state="installed", installedUTC=datetime.now(timezone.utc).isoformat())
    write(path, record)
    run(["xcrun", "devicectl", "--timeout", "10", "device", "process", "launch", "--device", config["device"],
         "--terminate-existing", BUNDLE], timeout=15)
    record.update(state="testing", launchedUTC=datetime.now(timezone.utc).isoformat(),
                  launchVerification="iPadOS accepted the launch request. Erik checks continued operation.")
    write(path, record)
    print(f"Build {number} installed. iPadOS accepted the launch request. Over to Erik. No further device actions.", flush=True)


def release_source():
    branch = subprocess.check_output(["git", "branch", "--show-current"], cwd=ROOT, text=True).strip()
    dirty = subprocess.check_output(
        ["git", "status", "--porcelain", "--untracked-files=no"], cwd=ROOT, text=True
    ).strip()
    if branch != "main" or dirty:
        raise ValueError("Merge and commit the change on main before preparing TestFlight.")
    untracked_inputs = subprocess.check_output(
        ["git", "ls-files", "--others", "--exclude-standard", "--", "Replica", "tools"], cwd=ROOT, text=True
    ).strip()
    if untracked_inputs:
        raise ValueError("Commit or remove untracked build inputs in Replica and tools before preparing TestFlight.")
    return subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()


def distribution_environment():
    environment = dict(os.environ)
    released = "/Applications/Xcode.app/Contents/Developer"
    if Path(released).exists():
        environment.setdefault("DEVELOPER_DIR", released)
    environment["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin:" + environment.get("PATH", "")
    return environment


def testflight(config, notes):
    from prepare_vocal_model import prepare
    from check_ipad_runtime import verify_embedded_frameworks
    from check_analysis_model_bundle import verify_analysis_models
    from check_native_engine_bundle import verify as verify_native_engine
    commit = release_source()
    environment = distribution_environment()
    prepare()
    verify_analysis_models()
    numbers = [int(p.stem) for p in RECORDS.glob("*.json") if p.stem.isdigit()]
    numbers += [int(p.name) for p in LOCAL.iterdir() if p.is_dir() and p.name.isdigit()]
    number = max([44, *numbers]) + 1
    folder = LOCAL / str(number)
    folder.mkdir()
    archive_path = folder / "GenErikDJ.xcarchive"
    log = folder / "archive.log"
    before = source_identity()
    record = dict(build=number, notes=notes, sourceCommit=commit, sourceSHA256=before,
                  state="archiving", distribution="TestFlight", feedback=[],
                  xcode=subprocess.check_output(["xcodebuild", "-version"], env=environment, text=True).strip(),
                  developerDirectory=environment.get("DEVELOPER_DIR"),
                  createdUTC=datetime.now(timezone.utc).isoformat(),
                  archive=str(archive_path.relative_to(ROOT)), log=str(log.relative_to(ROOT)))
    path = RECORDS / f"{number}.json"
    write(path, record)
    started = time.monotonic()
    print(f"Archiving TestFlight build {number}…", flush=True)
    try:
        with log.open("w") as output:
            run(["xcodebuild", "-quiet", "-project", "Replica/iPad/GenErikDJ.xcodeproj",
                 "-scheme", "GenErikDJ", "-configuration", "Release",
                 "-destination", "generic/platform=iOS", "-derivedDataPath", str(CACHE),
                 "-archivePath", str(archive_path), "-allowProvisioningUpdates",
                 "-jobs", "2", f"PRODUCT_BUNDLE_IDENTIFIER={BUNDLE}",
                 f"CURRENT_PROJECT_VERSION={number}", f"DEVELOPMENT_TEAM={config['team']}",
                 "CODE_SIGN_STYLE=Automatic", "INFOPLIST_KEY_CFBundleDisplayName=GenErik DJ",
                 "GENERIK_DEVELOPER_ACCESS=NO",
                 "TARGETED_DEVICE_FAMILY=1,2", "archive"], stdout=output, stderr=subprocess.STDOUT, env=environment)
        app = archive_path / "Products/Applications/GenErikDJ.app"
        verify_analysis_models(app)
        verify_native_engine(app, archive_path / "dSYMs/GenErikDJ.app.dSYM")
        if before != source_identity() or int(info(app)["CFBundleVersion"]) != number:
            raise ValueError("The source or archive identity changed. Export stopped.")
        if info(app).get("GenErikDeveloperAccess") != "NO":
            raise ValueError("Developer access must be disabled. Export stopped.")
        verify_embedded_frameworks(app)
        run(["codesign", "--verify", "--deep", "--strict", str(app)])
        record.update(state="archived", app=str(app.relative_to(ROOT)),
                      appSHA256=digest(app.rglob("*"), app),
                      archiveSHA256=digest(archive_path.rglob("*"), archive_path),
                      buildSeconds=round(time.monotonic() - started, 2))
        write(path, record)
    except Exception as error:
        record.update(state="archive-failed", failure=str(error),
                      buildSeconds=round(time.monotonic() - started, 2))
        write(path, record)
        raise
    export_testflight(config, number)
    return number


def export_testflight(config, number, upload=False):
    from check_analysis_model_bundle import verify_analysis_models
    from check_native_engine_bundle import verify as verify_native_engine
    path = RECORDS / f"{number}.json"
    record = json.loads(path.read_text())
    archive_path = ROOT / record["archive"]
    verify_analysis_models(archive_path / "Products/Applications/GenErikDJ.app")
    verify_native_engine(archive_path / "Products/Applications/GenErikDJ.app", archive_path / "dSYMs/GenErikDJ.app.dSYM")
    if record.get("archiveSHA256") != digest(archive_path.rglob("*"), archive_path):
        raise ValueError("The saved archive changed. Export stopped.")
    if info(archive_path / "Products/Applications/GenErikDJ.app").get("GenErikDeveloperAccess") == "YES":
        raise ValueError("Developer access is enabled. Export and upload stopped.")
    if info(archive_path / "Products/Applications/GenErikDJ.app").get("UISupportedExternalAccessoryProtocols"):
        raise ValueError("Remove external accessory protocols before distribution.")
    folder = archive_path.parent
    action = "upload" if upload else "export"
    attempt = 1
    while (folder / f"{action}-{attempt}.log").exists():
        attempt += 1
    log = folder / f"{action}-{attempt}.log"
    options = folder / f"{action}-{attempt}.plist"
    export_path = folder / f"{action}-{attempt}"
    options.write_bytes(plistlib.dumps({
        "method": "app-store-connect", "destination": "upload" if upload else "export",
        "teamID": config["team"], "signingStyle": "automatic",
        "manageAppVersionAndBuildNumber": False, "uploadSymbols": True,
        "iCloudContainerEnvironment": "Production",
    }))
    attempt_record = dict(action=action, log=str(log.relative_to(ROOT)), state="started")
    record.setdefault("distributionAttempts", []).append(attempt_record)
    write(path, record)
    print(f"{'Uploading' if upload else 'Exporting'} TestFlight build {number}…", flush=True)
    try:
        export_environment = distribution_environment()
        if record.get("developerDirectory"):
            export_environment["DEVELOPER_DIR"] = record["developerDirectory"]
        with log.open("w") as output:
            run(["xcodebuild", "-exportArchive", "-archivePath", str(archive_path),
                 "-exportPath", str(export_path), "-exportOptionsPlist", str(options),
                 "-allowProvisioningUpdates"], stdout=output, stderr=subprocess.STDOUT, env=export_environment)
        if upload:
            record["state"] = "uploaded-processing"
        else:
            packages = list(export_path.glob("*.ipa"))
            if len(packages) != 1:
                raise ValueError("Export did not produce one IPA. Check the export log.")
            record.update(state="exported", ipa=str(packages[0].relative_to(ROOT)),
                          ipaSHA256=hashlib.sha256(packages[0].read_bytes()).hexdigest())
        attempt_record.update(state="succeeded", finishedUTC=datetime.now(timezone.utc).isoformat())
    except Exception as error:
        record["state"] = action + "-failed"
        attempt_record.update(state="failed", failure=str(error))
        raise
    finally:
        write(path, record)
    print(f"Build {number}: {record['state']}. No device installation was performed.", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["run", "build", "deploy", "testflight", "export", "upload"])
    parser.add_argument("--four-deck-trial", action="store_true", help="Expose the four-deck opt-in on iPad")
    parser.add_argument("--notes", default="Incremental iPad test build")
    parser.add_argument("--number", type=int, help="Saved build to install, including rollback")
    parser.add_argument("--device", help="Override the saved test iPad device ID")
    parser.add_argument("--team", help="Override the saved signing team")
    parser.add_argument("--install-timeout", type=int, default=20, help="Installation limit in seconds")
    args = parser.parse_args()
    if args.four_deck_trial and args.action not in {"run", "build"}:
        parser.error("--four-deck-trial requires run or build.")
    if args.install_timeout < 1:
        parser.error("The installation limit must be at least one second.")
    if args.action in {"deploy", "export", "upload"} and args.number is None:
        parser.error(f"{args.action} requires --number")
    LOCAL.mkdir(parents=True, exist_ok=True)
    with (LOCAL / "cycle.lock").open("w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            parser.error("An iPad build or installation is already running.")
        config_path = LOCAL / "config.json"
        config = json.loads(config_path.read_text()) if config_path.exists() else {}
        config["install_timeout"] = args.install_timeout
        config["four_deck_trial"] = args.four_deck_trial
        for key in ["device", "team"]:
            if getattr(args, key):
                config[key] = getattr(args, key)
        required = (["team"] if args.action != "deploy" else []) + (["device"] if args.action in {"run", "deploy"} else [])
        if any(not config.get(key) for key in required):
            parser.error("Supply the signing team/device, or save TestBuilds/ipad/config.json.")
        if args.action == "testflight":
            testflight(config, args.notes)
            return
        if args.action in {"export", "upload"}:
            export_testflight(config, args.number, upload=args.action == "upload")
            return
        number = build(config, args.notes) if args.action != "deploy" else args.number
        if args.action == "run" or args.action == "deploy":
            deploy(config, number)


if __name__ == "__main__":
    try:
        main()
    except subprocess.TimeoutExpired:
        print("The iPad connection timed out. The saved build is ready. Reconnect and unlock the iPad, then retry deployment without rebuilding.", file=sys.stderr)
        sys.exit(1)
    except (subprocess.CalledProcessError, ValueError, FileNotFoundError) as error:
        print(f"Stopped: {error}", file=sys.stderr)
        sys.exit(1)
