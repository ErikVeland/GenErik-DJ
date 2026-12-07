"""Run the frozen Mac structure campaign and publish completed arrangements."""

import argparse
import fcntl
import json
import subprocess
import sys
import time
from pathlib import Path

from structure_backfill import write_new


def run(args):
    root = args.campaign
    summary = json.loads((root / "plan-summary.json").read_bytes())
    workers = range(summary["workers"])
    outputs = [root / f"worker-{index}" for index in workers]
    with (root / "campaign.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        processes = []
        try:
            for index, output in enumerate(outputs):
                with (root / f"worker-{index}.log").open("ab") as log:
                    process = subprocess.Popen(
                        ["/usr/sbin/taskpolicy", "-b", args.worker, "--structure-backfill",
                         root / f"plan-{index}.json", output],
                        stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
                    )
                processes.append(process)
            publish = [
                sys.executable, Path(__file__).with_name("publish_structure_backfill.py"), *outputs,
                "--environment", "production", "--key-id", args.key_id, "--signing-key", args.signing_key,
                "--receipt", root / "production-receipts.jsonl",
            ]
            retry = False
            while True:
                statuses = [process.poll() for process in processes]
                if not retry:
                    retry = subprocess.run(publish, check=False).returncode != 0
                else:
                    retry = False
                if all(status is not None for status in statuses):
                    if any(statuses) or retry:
                        raise RuntimeError(f"The structure campaign needs a retry: worker exits {statuses}.")
                    subprocess.run(publish, check=True)
                    prepared = sum(len(list(output.glob("structure-*.payload"))) for output in outputs)
                    verified = len((root / "production-receipts.jsonl").read_text().splitlines())
                    if prepared != verified:
                        raise RuntimeError("The saved arrangement count does not match the Production receipts.")
                    write_new(root / "finished.json", {
                        "workerExitCodes": statuses, "planned": summary["planned"],
                        "prepared": prepared, "verified": verified, "unresolved": summary["planned"] - prepared,
                    })
                    return
                time.sleep(120)
        finally:
            for process in processes:
                if process.poll() is None:
                    process.terminate()
            for process in processes:
                if process.poll() is None:
                    process.wait()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--campaign", type=Path, required=True)
    parser.add_argument("--worker", type=Path, required=True)
    parser.add_argument("--key-id", type=Path, required=True)
    parser.add_argument("--signing-key", type=Path, required=True)
    run(parser.parse_args())


if __name__ == "__main__":
    main()
