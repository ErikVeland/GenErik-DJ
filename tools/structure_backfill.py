"""Prepare the Mac structure backfill from the verified shared rhythm seed."""

import argparse
import base64
import collections
import gzip
import hashlib
import json
import os
import re
import struct
from pathlib import Path

DIGEST = re.compile(r"[0-9a-f]{64}")
RECORD = re.compile(r"structure-v[1-9][0-9]*-[0-9a-f]{64}")


def audio_key(audio):
    rate_bits, = struct.unpack(">Q", struct.pack(">d", audio["sampleRate"]))
    value = f'{audio["sha256"]}|{rate_bits}|{audio["frameCount"]}|{audio["channels"]}'
    return hashlib.sha256(value.encode()).hexdigest()


def write_new(path, value):
    content = (json.dumps(value, separators=(",", ":"), sort_keys=True) + "\n").encode()
    if path.exists():
        if path.read_bytes() != content:
            raise ValueError(f"The saved plan changed: {path}")
        return
    partial = path.with_suffix(".partial")
    partial.write_bytes(content)
    partial.replace(path)


def seed_inventory(seed, receipt, version):
    with seed.open("rb") as source:
        digest = hashlib.file_digest(source, "sha256").hexdigest()
    if digest != receipt["manifestSHA256"]:
        raise ValueError("The seed does not match the Production receipt.")
    inventory = {}
    with gzip.open(seed, "rb") as source:
        for line in source:
            record = json.loads(line)
            deep = json.loads(base64.b64decode(record["analysis"], validate=True))
            audio = deep["audio"]
            key = audio_key(audio)
            if record["recordName"] != "deep-v1-" + key or key in inventory:
                raise ValueError("The seed identity is invalid or repeated.")
            inventory[key] = {
                "recordName": f"structure-v{version}-{key}", "archive": None, "sources": [], "caches": [],
                "audioHash": audio["sha256"], "frames": audio["frameCount"], "sampleRate": audio["sampleRate"],
            }
    if len(inventory) != receipt["recordsAcknowledged"]:
        raise ValueError("The seed count does not match the Production receipt.")
    return inventory


def read_results(root, outbox, inventory):
    for entry in os.scandir(root):
        if not entry.name.endswith(".json"):
            continue
        result = json.loads(Path(entry.path).read_bytes())
        if result.get("error") or not result.get("deep") or not result.get("revisionID"):
            continue
        key = audio_key(result["deep"]["audio"])
        job = inventory.get(key)
        if job is None:
            continue
        revision = result["revisionID"]
        if not DIGEST.fullmatch(revision):
            raise ValueError("The saved revision name is invalid.")
        archive = outbox / (revision + ".payload")
        if not archive.is_file():
            continue
        if job["archive"] is None:
            job["archive"] = str(archive)
        if path := result.get("source"):
            if path not in job["sources"]:
                job["sources"].append(path)


def add_archives(outboxes, inventory):
    missing = collections.defaultdict(list)
    for job in inventory.values():
        if job["archive"] is None:
            missing[job["audioHash"]].append(job)
    if not missing:
        return
    for outbox in outboxes:
        for entry in os.scandir(outbox):
            if not entry.name.endswith(".json"):
                continue
            revision = json.loads(Path(entry.path).read_bytes())
            possible = missing.get(revision.get("audioSHA256"))
            if not possible:
                continue
            archive = Path(entry.path).with_suffix(".payload")
            if not archive.is_file():
                continue
            deep = json.loads(archive.read_bytes())["track"]["analysis"].get("deepBeatAnalysis")
            if not deep:
                continue
            job = inventory.get(audio_key(deep["audio"]))
            if job and job["archive"] is None:
                job["archive"] = str(archive)
                possible.remove(job)
                if not possible:
                    del missing[job["audioHash"]]
                if not missing:
                    return


def add_caches(backup, inventory, version):
    by_hash = collections.defaultdict(list)
    for job in inventory.values():
        by_hash[job["audioHash"]].append(job)
    for folder, suffix in (("Arrangements", "*.json"), ("RecoveryVersions", "*.payload")):
        for path in sorted((backup / folder).glob(suffix)):
            try:
                raw = path.read_bytes()
                if folder == "RecoveryVersions":
                    if hashlib.sha256(raw).hexdigest() != path.stem:
                        continue
                    encoded = json.loads(raw).get("arrangement")
                    if not encoded:
                        continue
                    raw = base64.b64decode(encoded, validate=True)
                cache = json.loads(raw)
            except (OSError, ValueError):
                continue
            if cache.get("version") != version or cache.get("automaticCues") is None:
                continue
            encoded = base64.b64encode(raw).decode("ascii")
            for job in by_hash.get(cache.get("content"), []):
                if encoded not in job["caches"]:
                    job["caches"].append(encoded)


def add_source_candidates(catalog, media, inventory):
    by_credits = collections.defaultdict(list)
    by_title = collections.defaultdict(list)
    for item in json.loads(catalog.read_bytes()):
        if item.get("path") and not item.get("protected"):
            title = item["title"].casefold()
            by_credits[(title, item["artist"].casefold())].append(item)
            by_title[title].append(item)

    for job in inventory.values():
        if not job["archive"]:
            continue
        identity = job["audioHash"]
        copies = [str(root / (identity + ".caf")) for root in media if (root / (identity + ".caf")).is_file()]
        job["sources"] = list(dict.fromkeys(copies + job["sources"]))
        if job["sources"] and any(Path(path).is_file() for path in job["sources"]):
            continue
        track = json.loads(Path(job["archive"]).read_bytes())["track"]
        key = (track["title"].casefold(), track["artist"].casefold())
        duration = job["frames"] / job["sampleRate"]
        candidates = [
            item["path"] for item in by_credits[key] if abs(item["duration"] - duration) <= 3
            and Path(item["path"]).is_file()
        ]
        if not candidates:
            candidates = [item["path"] for item in by_title[key[0]] if Path(item["path"]).is_file()]
        job["sources"] = list(dict.fromkeys(job["sources"] + candidates))


def prepare(args):
    args.output.mkdir(parents=True, exist_ok=True)
    receipt = json.loads(args.receipt.read_bytes())
    inventory = seed_inventory(args.seed, receipt, args.version)
    outboxes = []
    for phase in ("full", "ipad"):
        output = args.run / phase
        outboxes.append(output / "outbox")
        read_results(output / "results", outboxes[-1], inventory)
    for recovery in sorted((args.run / "source-recovery").iterdir()):
        output = recovery / "analysis"
        if (output / "results").is_dir():
            read_results(output / "results", output / "outbox", inventory)
    add_archives(outboxes, inventory)
    add_source_candidates(args.run / "mac-catalog.json", args.media, inventory)
    for backup in args.backup:
        add_caches(backup, inventory, args.version)

    jobs = []
    missing_archives = []
    for job in inventory.values():
        if job["archive"] is None:
            missing_archives.append(job["recordName"])
            continue
        jobs.append(job)
    jobs.sort(key=lambda job: (not bool(job["caches"]), job["frames"] / job["sampleRate"], job["recordName"]))
    summary = {
        "seed": len(inventory), "seedSHA256": receipt["manifestSHA256"], "version": args.version,
        "planned": len(jobs), "candidateCacheTracks": sum(bool(job["caches"]) for job in jobs),
        "missingArchives": missing_archives,
        "missingSourcePaths": [job["recordName"] for job in jobs if not job["sources"]],
        "workers": args.workers,
    }
    for job in jobs:
        for key in ("audioHash", "frames", "sampleRate"):
            del job[key]
    for worker in range(args.workers):
        write_new(args.output / f"plan-{worker}.json", jobs[worker::args.workers])
    write_new(args.output / "plan-summary.json", summary)
    print({**summary, "missingArchives": len(missing_archives),
           "missingSourcePaths": len(summary["missingSourcePaths"])}, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run", type=Path, required=True)
    parser.add_argument("--seed", type=Path, required=True)
    parser.add_argument("--receipt", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--backup", type=Path, action="append", default=[])
    parser.add_argument("--media", type=Path, action="append", default=[])
    parser.add_argument("--version", type=int, required=True)
    parser.add_argument("--workers", type=int, choices=range(1, 5), default=2)
    prepare(parser.parse_args())


if __name__ == "__main__":
    main()
