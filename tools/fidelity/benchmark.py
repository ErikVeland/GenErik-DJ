#!/usr/bin/env python3
"""Score the frozen host fidelity rubric using retained or executable reference evidence."""
import argparse
import gzip
import hashlib
import json
import re
import subprocess
import sys
import tempfile
import wave
import xml.etree.ElementTree as ET
from decimal import Decimal
from pathlib import Path
from struct import unpack_from

from capstone import Cs, CS_ARCH_ARM, CS_MODE_THUMB

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
R843_COLLECTION_SHA256 = "30fd4e008f0365408b9a22398dd5a390881281e3100106a57c5f5e0ca037abb3"


def digest(path):
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


def run_command(args, log):
    try:
        result = subprocess.run([str(arg) for arg in args], cwd=ROOT, capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.TimeoutExpired) as error:
        log.write_text(str(error) + "\n")
        return None
    log.write_text(result.stdout + result.stderr)
    return result


def command(args, log):
    result = run_command(args, log)
    return result.stdout if result is not None and result.returncode == 0 else None


def repository_source(commit, path):
    return subprocess.check_output(["git", "show", f"{commit}:{path}"], cwd=ROOT, text=True)


def export_observations():
    return json.loads(repository_source("archive/pre-cleanup-2026-11-04", "Analysis/export-format-observations.json"))


def nml_comparison(tool, collection, output):
    with tempfile.TemporaryDirectory(prefix="fidelity-nml-") as temporary:
        raw = Path(temporary) / "inspect.json"
        if command([tool, "inspect-traktor", collection, raw], Path(temporary) / "inspect.log") is None:
            (output / "host-nml.log").write_text("The host collection inspection failed. No metadata was retained.\n")
            return None
        report = json.loads(raw.read_text())
    source = collection.read_bytes()
    source_sha256 = hashlib.sha256(source).hexdigest()
    if report["summary"]["sourceSHA256"] != source_sha256:
        (output / "host-nml.log").write_text(
            "The collection changed during host inspection. Run the comparison on a settled copy.\n")
        return None
    document = ET.fromstring(gzip.decompress(source) if report["summary"]["encoding"] == "gzip" else source)
    entries = document.findall("./COLLECTION/ENTRY")
    errors = []
    for record in report["exampleReferences"]:
        entry = entries[record["entryIndex"]]
        identity = entry.find("ITUNES").attrib
        known = (
            int(identity["PERSISTENT_ID"], 16), float(identity["PLAYTIME"]) / 1000,
            float(entry.find("TEMPO").attrib["BPM"]), float(entry.find("CUE_V2[@TYPE='4']").attrib["START"]),
            [cue.attrib for cue in entry.findall("CUE_V2")],
        )
        actual = (
            record.get("persistentID"), record.get("durationSeconds"), record.get("bpm"), record.get("gridMilliseconds"),
            [cue["attributes"] for cue in record["rawEntry"]["children"] if cue["name"] == "CUE_V2"],
        )
        if actual != known:
            errors.append(record["entryIndex"])
    result = {
        "source_sha256": source_sha256, "original_entries": len(entries), "read_entries": report["records"],
        "samples": len(report["exampleReferences"]), "mismatched_entry_indices": errors,
        "identity_verified_against_audio": report["audioIdentityMatchesChecked"],
    }
    (output / "nml-comparison.json").write_text(json.dumps(result, indent=2) + "\n")
    return result


def recommendation_order_comparison(archive, host, catalogue):
    names = [scenario["name"] for scenario in catalogue["scenarios"]]
    identities = {track["id"] for track in catalogue["tracks"]} | {catalogue["seed"]["id"]}

    def top_tens(capture):
        by_name = {}
        for line in capture.splitlines():
            row = json.loads(line)
            name = row["scenario"]
            ids = [match["id"] for match in row["result"]]
            if name not in names or name in by_name or len(ids) < 10:
                raise ValueError("Expected one top-ten list per catalogue scenario.")
            if len(ids) != len(set(ids)) or not set(ids).issubset(identities):
                raise ValueError("The capture contains duplicate or unknown track IDs.")
            by_name[name] = ids[:10]
        if set(by_name) != set(names):
            raise ValueError("The capture is missing a catalogue scenario.")
        return by_name

    expected, actual = top_tens(archive), top_tens(host)
    scenarios = [{"name": name, "tdj1": expected[name], "generik": actual[name]} for name in names]
    differences = sum(row["tdj1"] != row["generik"] for row in scenarios)
    order = f"Top-ten order differs in {differences} of {len(scenarios)} shared catalogue scenarios."
    if not differences:
        order = f"Top-ten order agrees in all {len(scenarios)} synthetic catalogue scenarios."
    return {
        "status": "different" if differences else "unverified",
        "evidence": f"{order} Original visible indicators and real library history still require comparison.",
        "scenarios": scenarios,
    }


def compare(args, rubric):
    reference = args.reference.read_bytes()
    if digest(args.reference) != rubric["reference_sha256"]:
        raise SystemExit("The original executable SHA-256 does not match the rubric.")
    args.output.mkdir(parents=True, exist_ok=True)
    evidence = {}
    reference_logs = {}
    host_log = (args.output / "host-cases.log").read_text()

    def check(case, result, detail):
        evidence[case] = {"status": "match" if result else "different", "evidence": detail}

    def open_case(case, detail):
        evidence[case] = {"status": "unverified", "evidence": detail}

    def passed(name):
        return re.search(rf"Test {re.escape(name)}\([^\n]*\)(?: with \d+ test cases)? passed after", host_log) is not None

    def arm(name):
        log = args.output / f"arm-{name}.log"
        result = run_command([sys.executable, HERE / f"arm_{name}.py", args.reference, args.transport], log)
        status = result.returncode if result is not None else None
        reference_logs[name] = status in (0, 3)
        return status

    for case, name, detail in [
        ("T01", "grid", "2,098 exact archive and host fixed-grid selections"),
        ("T02", "loop", "270 exact loop scheduling selections"),
        ("W01", "stripe", "560 exact stripe target and execution-beat pairs"),
        ("M02", "flux", "1,090 exact synced Flux exit beats"),
    ]:
        status = arm(name)
        if status == 0:
            check(case, True, detail)
        elif status == 3:
            check(case, False, f"Reference and host results differ. See arm-{name}.log.")
        else:
            open_case(case, f"Replay did not complete. See arm-{name}.log.")

    play = arm("synced_play")
    if play == 0:
        open_case("T04", "The ordinary launch planner matched 1,460 target pairs. Queued cancellation and parked Stop frames remain open.")
    elif play == 3:
        check("T04", False, "Ordinary launch target pairs differ. See arm-synced_play.log.")

    timing_binary = args.output / "transport-timing"
    timing_build = command(
        ["xcrun", "clang", "-std=c11", "-O2", "-I", ROOT / "Replica/Sources/CTDJTransport/include",
         HERE / "transport_timing_probe.c", args.transport, "-o", timing_binary],
        args.output / "host-transport-timing-build.log")
    if timing_build is not None:
        timing = run_command(
            [sys.executable, HERE / "compare_transport_timing.py", args.reference, timing_binary],
            args.output / "paired-transport-timing.log")
        timing_complete = timing is not None and timing.returncode in (0, 3)
        reference_logs["transport_timing"] = timing_complete
        if timing_complete:
            compared = json.loads(timing.stdout)
            peak = compared["peak_error_ms"]
            count = len(compared["cases"])
            check("A02", timing.returncode == 0,
                  f"{count} paired Hotcue onsets. Maximum error {peak:.3f} ms on a shared 44.1 kHz callback clock "
                  "after removing the scheduled wait. Host resident and prepared streaming output agree.")
            if (offset := abs(compared["source_alignment"]["distance_frames"])) > 1:
                check("T05", False,
                      f"Unity-rate playing Hotcue audio differs by {offset} source frames after fade settlement.")
            else:
                open_case("T05", "The settled unity-rate playing Hotcue tags agree. Full stored-loop release and "
                          "paired PCM at other rates remain open.")
            audition = run_command(
                [sys.executable, HERE / "compare_saved_loop_audition.py", args.reference, timing_binary],
                args.output / "paired-saved-loop-audition.log")
            audition_complete = audition is not None and audition.returncode == 0
            reference_logs["saved_loop_audition"] = audition_complete
            if audition_complete:
                rows = json.loads(audition.stdout)
                distance = max(abs(row["native_minus_archive_source_frames"]) for row in rows)
                if distance > 1:
                    prior = evidence["T05"]["evidence"] + " " if evidence["T05"]["status"] == "different" else ""
                    check("T05", False, prior + f"In {len(rows)} paired prepared-loop previews the parked cue and "
                          f"loop bounds agree. The first audible source position differs by up to {distance:.1f} frames.")
                elif evidence["T05"]["status"] == "unverified":
                    open_case("T05", "The settled unity-rate playing Hotcue tags agree. "
                              f"All {len(rows)} prepared-loop auditions match the first audible source frame within one "
                              "frame and retain the parked cue and bounds. Promoted lift PCM and other rates remain open.")
            release = run_command(
                [sys.executable, HERE / "compare_saved_loop_release.py", args.reference, timing_binary],
                args.output / "paired-saved-loop-release.log")
            release_complete = release is not None and release.returncode == 0
            reference_logs["saved_loop_release"] = release_complete
            if release_complete:
                release_rows = json.loads(release.stdout)
                differences = [abs(row["settled_source_difference"]) for row in release_rows
                               if row["flux"] and "settled_source_difference" in row]
                if differences and max(differences) > 1:
                    prior = evidence["T05"]["evidence"] + " " if evidence["T05"]["status"] == "different" else ""
                    check("T05", False, prior + "The rendered source position after a promoted Flux lift "
                          f"differs by up to {max(differences):.1f} frames in {len(differences)} paired cases.")
                elif differences and evidence["T05"]["status"] == "unverified":
                    open_case("T05", "The unity-rate playing Hotcue and prepared-loop auditions agree. "
                              f"All {len(differences)} promoted Flux lifts with playable reference PCM agree "
                              "within one source frame after the fade. Other rates and loop seams remain open.")
            stops = compared["stop_cases"]
            difference = max(case["distance_frames"] for case in stops)
            if difference > 1e-4:
                check("T04", False,
                      f"{len(stops)} paired active Stop cases. The original rounds the parked position "
                      f"to 1/4096 beat. GenErik retains the selected frame. Maximum difference {difference:.3f} frames.")
    else:
        reference_logs["transport_timing"] = False

    if arm("grid_group") == 0:
        binary = args.output / "grid-group"
        compiler = command(
            ["xcrun", "clang", "-I", ROOT / "Replica/Sources/CTDJTransport/include",
             HERE / "grid_group.c", args.transport, "-o", binary], args.output / "host-grid-group-build.log")
        if compiler is not None:
            grouped = command([binary, "--group"], args.output / "host-grid-group.log")
            controls = command([binary], args.output / "host-grid-unrelated.log")
            if grouped is not None and controls is not None:
                check("T03", True, "6 original matching-ID cases and 6 controls. 24 host cases across both edit directions.")
    if "T03" not in evidence:
        open_case("T03", "A group propagation probe did not complete. See the reference and host logs.")

    if passed("offlineFidelityLoader") and (args.output / "host-loader.json").exists():
        expected = json.loads((args.output / "arm-loader.json").read_text())
        actual = json.loads((args.output / "host-loader.json").read_text())
        vector = lambda row: (row["start"], row["end"], row["travel"], row.get("edge"))
        if [vector(row) for row in expected] != [vector(row) for row in actual]:
            raise SystemExit("Loader traces use different input vectors.")
        for case, use_edge in [("B01", False), ("B02", True)]:
            tested = [(old.get("deck"), new.get("deck")) for old, new in zip(expected, actual)
                      if (old["edge"] is not None) == use_edge]
            if tested:
                equal = sum(old == new for old, new in tested)
                detail = f"{equal}/{len(tested)} deck decisions agree"
                if equal != len(tested):
                    detail += f". Original and host decisions that differ {[(a, b) for a, b in tested if a != b]}"
                check(case, equal == len(tested), detail)

    instructions = Cs(CS_ARCH_ARM, CS_MODE_THUMB)

    def disassembly(address, end):
        return [(item.mnemonic, item.op_str) for item in instructions.disasm(reference[address:end], address)]

    if passed("stripePinchKeepsTheCentreAndHandsOffEitherFinger"):
        assert ("vdiv.f32", "s0, s2, s0") in disassembly(0xf6138, 0xf6150)
        assert ("mov.w", "r2, #0x3f000000") in disassembly(0xe04aa, 0xe04b0)
        check("W02", True, "ARM ratio and 0.5 pivot agree with four host pinch cases. Rendering and cancellation timing are separate.")
    waveform = repository_source(args.source, "Replica/Sources/TDJInterface/ReplicaView.swift")
    if disassembly(0xe0fc8, 0xe0fd4) and "BandWaveformColumns(" in waveform:
        check("W03", False, "Original cached plot tiles at 0xe0fc8. GenErik uses band and stem-aware waveform shaping.")
    if passed("superSlicerPitchRateFollowsTheRowAndStaysFixedWithinIt"):
        _, down, neutral, up = unpack_from("<4I", reference, 0x32d2c0)
        coefficients = unpack_from("<4I", reference, 0x17d568)
        check("M01", (down, neutral, up, coefficients[0], coefficients[2]) == (14, 1, 13, 3072, 5468),
              "Archive mode table and literals agree with six host Pitch positions plus the centre row.")
    if passed("verticalEQTapsCentreButDragsThroughIt"):
        fader = repository_source(args.source, "Replica/Sources/TDJInterface/FaderGestureSession.swift")
        band = unpack_from("<d", reference, 0x3b7558)[0]
        if band == 0.075 and re.search(r"\b0\.075\b", fader):
            check("M03", True, "The documented ARM track-touch band is ±7.5%. Host source uses the same band and the reset test passed.")

    if args.collection:
        result = nml_comparison(args.tool, args.collection, args.output)
        if result and result["source_sha256"] != R843_COLLECTION_SHA256:
            open_case("P05", "The supplied collection has a different SHA-256 from the frozen R843 reference. "
                             "See nml-comparison.json for the supplied collection's import result.")
        elif result and result["samples"]:
            check("P05", result["original_entries"] == result["read_entries"] and not result["mismatched_entry_indices"],
                  f"{result['read_entries']} retained entries and {result['samples']} checked for identity, tempo, cue and grid fields.")

    history = arm("history")
    if history == 0 and passed("ipadRecommendationPartnerBoostAndPlayedWindowChangeOrder"):
        ranker = repository_source(args.source, "Replica/Sources/TDJCore/BrowserRecommendations.swift")
        recent = re.search(r"recentPlayWindow:\s*TimeInterval\s*=\s*30\s*\*\s*60", ranker)
        recent = recent and re.search(r"100\s*\*\s*max\(0,\s*1\s*-\s*age\s*/\s*recentPlayWindow\)", ranker)
        partner = re.search(r"let pairBonus\s*=.*\?\s*0\.0\s*:\s*10\.0", ranker)
        loaded = re.search(r"let loadedPenalty\s*=.*\?\s*0\s*:\s*1000", ranker)
        for case, matches, explanation in [
            ("R01", recent, "ARM −100/−50/0 at 0/900/1,800 s. Host decay and expiry agree for eligible tracks."),
            ("R02", partner, "ARM +10 stored-partner coefficient. Host code and rank promotion agree in the fixture."),
            ("R03", loaded, "ARM −1,000 score and host 1,000-point rank demotion agree in direction and magnitude in isolation. Overall scoring is open."),
        ]:
            if matches:
                check(case, True, explanation)
            else:
                open_case(case, "The host coefficient needs review against the emitted ARM result.")

    if passed("offlineFidelityHistoryTimerOverlap"):
        cadence = command(
            [sys.executable, HERE / "arm_display_interval.py", args.reference],
            args.output / "arm-display-interval.log")
        overlap = command(
            [sys.executable, HERE / "arm_history_sequence.py", args.reference, "--timer-overlap"],
            args.output / "arm-history-timer-overlap.log")
        reference_logs["history_timer_overlap"] = cadence is not None and overlap is not None
        if cadence is not None and overlap is not None and "timer interval 0.03333333 seconds" in cadence:
            check("R04", False, "On the archived 30 Hz fallback timer, 600 centred updates leave both partner "
                  "IDs unset at 20 s. GenErik learns both IDs at 20 s on the same clock. Original restart remains open.")

    if passed("offlineFidelityRecommendations"):
        archive = command([sys.executable, HERE / "arm_recommendation_catalogue.py", args.reference],
                          args.output / "arm-recommendation-catalogue.log")
        reference_logs["recommendation_catalogue"] = archive is not None
        if archive is None:
            open_case("R05", "The archived recommendation replay did not complete. See arm-recommendation-catalogue.log.")
        else:
            fixture = HERE / "recommendation_catalogue.json"
            try:
                host = (args.output / "host-recommendations.jsonl").read_text()
                report = recommendation_order_comparison(archive, host, json.loads(fixture.read_text()))
            except (OSError, ValueError, TypeError, KeyError) as error:
                open_case("R05", f"The paired recommendation capture is incomplete or invalid. {error}")
            else:
                report["catalogue_sha256"] = digest(fixture)
                (args.output / "recommendation-comparison.json").write_text(json.dumps(report, indent=2) + "\n")
                evidence["R05"] = {key: report[key] for key in ("status", "evidence")}

    exports = args.output / "exports" / "wav"
    wavs = sorted(exports.glob("*.wav"))
    if len(wavs) == 1:
        observed = export_observations()
        with wave.open(str(wavs[0])) as audio:
            fmt = (audio.getnchannels(), audio.getframerate(), audio.getsampwidth(), audio.getcomptype())
        formats = observed["verified_wav_format_counts"]
        reference_formats = {(item["channels"], item["sample_rate"], item["bytes_per_sample"], item["compression"])
                             for item in formats}
        check("S02", reference_formats == {fmt},
              f"Host WAV header {fmt} compared with {sum(item['files'] for item in formats)} original exports.")
        companions = sorted(file.suffix for file in exports.iterdir() if file != wavs[0])
        if companions == [".xml"]:
            try:
                root = ET.parse(wavs[0].with_suffix(".xml")).getroot()
                tracklist = root.find("tracklist")
                rows = list(tracklist) if tracklist is not None else []
                root_match = {"tag": root.tag, "attributes": root.attrib} in observed["root_variants"]
                attributes = observed["attributes_by_tag"]
                schema_matches = (root_match and tracklist is not None and list(root) == [tracklist] and
                                  not tracklist.attrib and
                                  all(row.tag == "track" and set(row.attrib) == set(attributes["track"])
                                      for row in rows))
                expected = {"name": 'Track "A" <Live>', "artist": "Björk & Co.", "guid": "000000001234ABCD",
                            "starttime": "2", "restype": "local"}
                check("S03", schema_matches and [row.attrib for row in rows] == [expected],
                      f"WAV companion XML compared with {observed['xml_files']} original schemas and the known interval fixture.")
            except (OSError, ET.ParseError):
                check("S03", False, "The WAV companion XML could not be read.")
        elif companions:
            check("S03", False, f"Original companion XML. Host WAV companion {', '.join(companions)}.")

    return evidence, reference_logs


def score(args, rubric, evidence, reference_logs):
    categories = []
    case_count = {"match": 0, "different": 0, "unverified": 0}
    for row in rubric["categories"]:
        weight = Decimal(row["weight"])
        points_per_case = weight / len(row["cases"])
        points = {status: Decimal(0) for status in case_count}
        cases = []
        for case, title, tolerance in row["cases"]:
            outcome = evidence.get(case, {
                "status": "unverified", "evidence": "Comparable TDJ1 run or reference output is unavailable."
            })
            status = outcome["status"]
            points[status] += points_per_case
            case_count[status] += 1
            cases.append({"id": case, "title": title, "tolerance": tolerance, **outcome})
        categories.append({"name": row["name"], "weight": weight, "baseline": weight * row["baseline"] / 100,
                           **points, "cases": cases})
    totals = {key: sum(row[key] for row in categories) for key in ("weight", "baseline", *case_count)}
    assert totals["weight"] == sum(totals[status] for status in case_count) == 100
    lower, upper = totals["match"], totals["match"] + totals["unverified"]
    return {
        "app_source": args.source, "reference_build": rubric["reference_build"],
        "reference_sha256": rubric["reference_sha256"], "rubric_sha256": digest(HERE / "rubric.json"),
        "totals": totals, "fidelity_interval": [lower, upper],
        "interval_relative_to_baseline": [lower - totals["baseline"], upper - totals["baseline"]],
        "case_count": case_count, "arm_probe_completion": reference_logs, "categories": categories,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ("reference", "transport", "tool", "output"):
        parser.add_argument(f"--{key}", type=lambda value: Path(value).resolve(), required=True)
    parser.add_argument("--collection", type=lambda value: Path(value).resolve())
    parser.add_argument("--source", required=True)
    args = parser.parse_args()
    args.source = subprocess.check_output(["git", "rev-parse", f"{args.source}^{{commit}}"], cwd=ROOT, text=True).strip()
    rubric = json.loads((HERE / "rubric.json").read_text())
    result = score(args, rubric, *compare(args, rubric))
    def decimal_number(value):
        if isinstance(value, Decimal):
            return float(value)
        raise TypeError(type(value))
    encoded = json.dumps(result, indent=2, default=decimal_number)
    (args.output / "result.json").write_text(encoded + "\n")
    print(encoded)


if __name__ == "__main__":
    main()
