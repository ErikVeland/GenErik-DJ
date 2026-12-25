#!/usr/bin/env python3
"""Fail release preparation if any intended offline model is missing or altered."""
import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FOLDERS = ('StemModelAssets', 'LiveStemModelAssets', 'VocalModelAssets')


def file_manifest(folder):
    result = {}
    for path in folder.rglob('*'):
        if path.is_file() and path.name != '.DS_Store':
            with path.open('rb') as stream:
                result[str(path.relative_to(folder))] = (path.stat().st_size, hashlib.file_digest(stream, 'sha256').hexdigest())
    return result


def verify_analysis_models(app=None):
    source = ROOT / 'Replica/Sources/TDJInterface'
    model = json.loads((source / 'VocalModelAssets/model.json').read_text())
    if model['license'] != 'MIT':
        raise ValueError('Unexpected vocal model license; inspect the pinned resource before release.')
    if app is not None:
        app = Path(app)
        if not app.is_dir():
            raise ValueError(f'Expected an extracted application bundle: {app}')
    for name in FOLDERS:
        expected = file_manifest(source / name)
        if not expected:
            raise ValueError(f'Model source folder is empty: {name}')
        if name == 'VocalModelAssets':
            if expected.get(model['filename']) != (model['bytes'], model['sha256']):
                raise ValueError('Pinned vocal model absent/invalid. Run tools/prepare_vocal_model.py with the approved local source.')
            if not {'Whisper-LICENSE.txt','whisper.cpp-LICENSE.txt'} <= set(expected):
                raise ValueError('Vocal model licenses are missing.')
        if app is not None:
            paths = list(app.rglob(name))
            if len(paths) != 1:
                raise ValueError(f'{name}: expected one bundled directory, found {len(paths)}')
            actual = file_manifest(paths[0])
            missing, extra = set(expected) - set(actual), set(actual) - set(expected)
            changed = {k for k in expected.keys() & actual.keys() if expected[k] != actual[k]}
            if missing or extra or changed:
                raise ValueError(f'{name}: missing {sorted(missing)}, extra {sorted(extra)}, changed {sorted(changed)}')
        print(f'{name}: {len(expected)} files, {sum(v[0] for v in expected.values())} bytes; ' +
              ('source and app hashes match' if app is not None else 'source verified'), flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--app', type=Path, help='Verify actual signed or extracted app payload; omit for preflight source validation.')
    args = parser.parse_args()
    verify_analysis_models(args.app)
