"""Publish reviewed CloudKit contributions and refresh the public track total."""

import argparse
import base64
import hashlib
import json
import os
import re
import subprocess
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from urllib.request import Request, urlopen

CATALOGUE = "SharedAnalysisV1"
INTAKE = "SharedAnalysisSubmissionV1"
SUMMARY = "SharedAnalysisTotalV1"
TOTAL_ID = "shared-analysis-total-v1"
TRACK_NAME = re.compile(r"deep-v1-[0-9a-f]{64}")


def base64_text(data):
    return base64.b64encode(data).decode("ascii")


class CloudKit:
    def __init__(self, environment, key_id, private_key):
        self.prefix = f"/database/1/iCloud.org.generikdj.analysis/{environment}/public/records/"
        self.key_id = key_id
        self.private_key = private_key

    def request(self, endpoint, payload):
        path = self.prefix + endpoint
        body = json.dumps(payload, separators=(",", ":")).encode()
        date = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        digest = base64_text(hashlib.sha256(body).digest())
        signature = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", self.private_key],
            input=f"{date}:{digest}:{path}".encode(), capture_output=True, check=True,
        ).stdout
        request = Request("https://api.apple-cloudkit.com" + path, body, headers={
            "Content-Type": "application/json",
            "X-Apple-CloudKit-Request-KeyID": self.key_id,
            "X-Apple-CloudKit-Request-ISO8601Date": date,
            "X-Apple-CloudKit-Request-SignatureV1": base64_text(signature),
        })
        with urlopen(request, timeout=20) as response:
            return json.load(response)


def successful(record):
    if code := record.get("serverErrorCode"):
        raise RuntimeError(f"CloudKit record operation failed ({code}).")
    return record


def save(client, operation, record_type, name, field, value):
    record = {
        "recordName": name,
        "recordType": record_type,
        "fields": {field: {"type": "BYTES", "value": value}},
    }
    reply = client.request("modify", {"operations": [{"operationType": operation, "record": record}]})
    (saved,) = reply["records"]
    return saved


def refresh_total(client):
    request = {"query": {"recordType": CATALOGUE}, "desiredKeys": [], "resultsLimit": 200}
    names = set()
    cursors = set()
    while True:
        page = client.request("query", request)
        for record in page["records"]:
            name = successful(record)["recordName"]
            if TRACK_NAME.fullmatch(name):
                names.add(name)
        cursor = page.get("continuationMarker")
        if not cursor:
            break
        if cursor in cursors:
            raise RuntimeError("CloudKit repeated a catalogue page.")
        cursors.add(cursor)
        request["continuationMarker"] = cursor
    total = len(names)
    successful(save(client, "forceUpdate", SUMMARY, TOTAL_ID, "summary", base64_text(str(total).encode())))
    return total


def publish(client, submission, validator):
    (record,) = client.request("lookup", {
        "records": [{"recordName": submission}], "desiredKeys": ["analysis"],
    })["records"]
    if successful(record)["recordType"] != INTAKE:
        raise ValueError("The selected record is not an analysis submission.")
    encoded = record["fields"]["analysis"]["value"]
    if len(encoded) > 4 * ((65536 + 2) // 3):
        raise ValueError("The submission exceeds the analysis size limit.")
    with tempfile.TemporaryDirectory() as directory:
        payload = Path(directory) / "analysis.json"
        payload.write_bytes(base64.b64decode(encoded, validate=True))
        checked = subprocess.run([validator, "validate-shared-analysis", str(payload)],
                                 capture_output=True, check=True)
    validated = json.loads(checked.stdout)
    name = validated["name"]
    if not TRACK_NAME.fullmatch(name) or submission != "submission-" + name:
        raise ValueError("The submission does not match its audio identity.")
    saved = save(client, "create", CATALOGUE, name, "analysis", validated["payload"])
    if saved.get("serverErrorCode") != "CONFLICT":
        successful(saved)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--environment", choices=("development", "production"), required=True)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("refresh-total")
    review = commands.add_parser("publish-reviewed")
    review.add_argument("submission")
    review.add_argument("--validator", required=True)
    args = parser.parse_args()
    client = CloudKit(args.environment, os.environ["GENERIK_CLOUDKIT_POOL_KEY_ID"],
                      os.environ["GENERIK_CLOUDKIT_POOL_PRIVATE_KEY"])
    if args.command == "publish-reviewed":
        publish(client, args.submission, args.validator)
    print(refresh_total(client))


if __name__ == "__main__":
    main()
