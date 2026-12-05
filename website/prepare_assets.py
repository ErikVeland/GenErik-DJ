#!/usr/bin/env python3
"""Make proportional web copies of the recorded app captures."""
import hashlib
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parent
MANIFEST = ROOT / 'image-provenance.json'


def prepare_assets():
    entries = json.loads(MANIFEST.read_text())
    for entry in entries:
        source = REPO / entry['source']
        if hashlib.sha256(source.read_bytes()).hexdigest() != entry['sha256']:
            raise ValueError(f"Capture checksum differs for {source}")
        target = ROOT / entry['asset']
        if target.suffix == '.png':
            target.write_bytes(source.read_bytes())
        else:
            subprocess.run(
                ['magick', str(source), '-resize', str(entry['width']), '-strip',
                 '-quality', '88', str(target)],
                check=True,
            )


if __name__ == '__main__':
    prepare_assets()
