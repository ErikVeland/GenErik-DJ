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
        rotation = entry.get('rotation')
        frame = entry.get('frameSeconds')
        if target.suffix == '.png' and rotation is None and frame is None:
            target.write_bytes(source.read_bytes())
        else:
            input_path = str(source)
            input_data = None
            if frame is not None:
                input_path = 'png:-'
                input_data = subprocess.run(
                    ['ffmpeg', '-v', 'error', '-ss', str(frame), '-i', str(source),
                     '-frames:v', '1', '-c:v', 'png', '-f', 'image2pipe', '-'],
                    check=True, capture_output=True,
                ).stdout
            orientation = ['-rotate', str(rotation)] if rotation is not None else []
            subprocess.run(
                ['magick', input_path, *orientation, '-resize', str(entry['width']), '-strip',
                 '-quality', '88', str(target)],
                check=True, input=input_data,
            )


if __name__ == '__main__':
    prepare_assets()
