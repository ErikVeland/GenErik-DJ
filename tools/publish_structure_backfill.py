"""Publish automatic song arrangements alongside the existing rhythm records."""

import argparse
import base64
import concurrent.futures
import hashlib
import json
import time
from pathlib import Path
from urllib.error import HTTPError, URLError

from shared_analysis_pool import CATALOGUE, CloudKit, successful
from structure_backfill import RECORD, audio_key


def record_payload(path):
    raw = path.read_bytes()
    if len(raw) > 65536 or not RECORD.fullmatch(path.stem):
        raise ValueError(f"The saved payload has an invalid name or size: {path}")
    value = json.loads(raw)
    if set(value) != {"audio", "arrangement", "version"}:
        raise ValueError(f"The saved payload has unexpected fields: {path}")
    if path.stem != f'structure-v{value["version"]}-{audio_key(value["audio"])}':
        raise ValueError(f"The saved payload does not match the recording: {path}")
    return base64.b64encode(raw).decode("ascii")


def lookup(client, names, desired_keys):
    response = client.request("lookup", {
        "records": [{"recordName": name} for name in names], "desiredKeys": desired_keys,
    })
    records = response["records"]
    if len(records) != len(names) or {record["recordName"] for record in records} != set(names):
        raise RuntimeError("CloudKit did not return every requested record.")
    return {record["recordName"]: record for record in records}


def publish_batch(client, rows):
    names = [name for name, _ in rows]
    rhythm_names = ["deep-v1-" + name.rsplit("-", 1)[1] for name in names]
    for record in lookup(client, rhythm_names, []).values():
        if successful(record)["recordType"] != CATALOGUE:
            raise RuntimeError("The structure record is missing its shared rhythm result.")
    response = client.request("modify", {"atomic": False, "desiredKeys": [], "operations": [
        {"operationType": "create", "record": {
            "recordName": name, "recordType": CATALOGUE,
            "fields": {"analysis": {"type": "BYTES", "value": payload}},
        }}
        for name, payload in rows
    ]})
    records = response["records"]
    if len(records) != len(names) or {record["recordName"] for record in records} != set(names):
        raise RuntimeError("CloudKit did not acknowledge every arrangement.")
    for record in records:
        if record.get("serverErrorCode") != "CONFLICT":
            successful(record)
    received = lookup(client, names, ["analysis"])
    for name, payload in rows:
        record = successful(received[name])
        if record["recordType"] != CATALOGUE or record["fields"]["analysis"]["value"] != payload:
            raise RuntimeError(f"The published arrangement differs: {name}")


def publish_with_retry(client, rows):
    for attempt in range(8):
        try:
            publish_batch(client, rows)
            return
        except HTTPError as error:
            if error.code not in {429, 500, 502, 503, 504} or attempt == 7:
                raise
            retry = error.headers.get("Retry-After", "")
            delay = float(retry) if retry.isdecimal() else 0
        except (URLError, TimeoutError):
            if attempt == 7:
                raise
            delay = 0
        except RuntimeError as error:
            if attempt == 7 or not any(code in str(error) for code in (
                "TRY_AGAIN_LATER", "REQUEST_RATE_LIMITED", "SERVICE_UNAVAILABLE",
            )):
                raise
            delay = 0
        time.sleep(max(delay, min(30, 2 ** attempt)))


def pending_batches(files, done):
    batch, size = [], 0
    for file in files:
        if file.stem in done:
            continue
        payload = record_payload(file)
        if batch and (len(batch) == 60 or size + len(payload) > 700000):
            yield batch
            batch, size = [], 0
        batch.append((file.stem, payload))
        size += len(payload)
    if batch:
        yield batch


def publish(args):
    paths = sorted(file for folder in args.results for file in folder.glob("structure-*.payload"))
    if len({path.stem for path in paths}) != len(paths):
        raise ValueError("An arrangement appears in more than one result folder.")
    args.receipt.parent.mkdir(parents=True, exist_ok=True)
    if args.receipt.exists():
        done = {json.loads(line)["recordName"] for line in args.receipt.read_text().splitlines()}
    else:
        done = set()
    client = CloudKit(args.environment, args.key_id.read_text().strip(), str(args.signing_key))
    batches = pending_batches(paths, done)
    with args.receipt.open("a") as receipt, concurrent.futures.ThreadPoolExecutor(args.workers) as executor:
        while window := [batch for _, batch in zip(range(args.workers), batches)]:
            for batch, _ in zip(window, executor.map(lambda batch: publish_with_retry(client, batch), window)):
                for name, payload in batch:
                    digest = hashlib.sha256(base64.b64decode(payload)).hexdigest()
                    receipt.write(json.dumps({"recordName": name, "sha256": digest}) + "\n")
                receipt.flush()
                done.update(name for name, _ in batch)
                print(f"{args.environment}: verified {len(done)} arrangements.", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results", nargs="+", type=Path)
    parser.add_argument("--environment", choices=("development", "production"), required=True)
    parser.add_argument("--key-id", type=Path, required=True)
    parser.add_argument("--signing-key", type=Path, required=True)
    parser.add_argument("--receipt", type=Path, required=True)
    parser.add_argument("--workers", type=int, choices=(1, 2, 3), default=1)
    publish(parser.parse_args())


if __name__ == "__main__":
    main()
