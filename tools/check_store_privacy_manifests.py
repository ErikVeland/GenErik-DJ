#!/usr/bin/env python3
"""Read-only validation of platform-specific App Store privacy declarations."""
import json
import plistlib
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REPLICA = ROOT / 'Replica'


def target_privacy_manifest(project: Path, target_name: str) -> Path:
    data = json.loads(subprocess.check_output([
        '/usr/bin/plutil', '-convert', 'json', '-o', '-', str(project)
    ]))
    objects = data['objects']
    project_root = project.parent.parent
    main_group = objects[data['rootObject']]['mainGroup']
    parents = {child: key for key, item in objects.items()
               for child in item.get('children', []) if item.get('isa') == 'PBXGroup'}
    target, = [o for o in objects.values() if o.get('isa') == 'PBXNativeTarget'
               and o.get('name') == target_name]
    refs = [objects[objects[file]['fileRef']] for phase in target['buildPhases']
            if objects[phase]['isa'] == 'PBXResourcesBuildPhase'
            for file in objects[phase]['files'] if objects[file].get('fileRef')]
    ref, = [o for o in refs if o.get('path') == 'PrivacyInfo.xcprivacy']
    key, = [k for k, value in objects.items() if value is ref]
    path = Path(ref['path'])
    while key != main_group:
        key = parents[key]
        group = objects[key]
        assert group['sourceTree'] == '<group>'
        if group.get('path'):
            path = Path(group['path']) / path
    return (project_root / path).resolve()


def main():
    ios = REPLICA / 'iPad' / 'PrivacyInfo.xcprivacy'
    mac = REPLICA / 'Mac' / 'PrivacyInfo.xcprivacy'
    ios_manifest, mac_manifest = [plistlib.loads(p.read_bytes()) for p in (ios, mac)]
    assert len(ios_manifest['NSPrivacyCollectedDataTypes']) == 2
    assert set(entry['NSPrivacyCollectedDataType'] for entry in
               ios_manifest['NSPrivacyCollectedDataTypes']) == {
        'NSPrivacyCollectedDataTypeUserID', 'NSPrivacyCollectedDataTypeOtherDataTypes'
    }
    for entry in ios_manifest['NSPrivacyCollectedDataTypes']:
        assert entry['NSPrivacyCollectedDataTypeLinked'] is True
        assert entry['NSPrivacyCollectedDataTypeTracking'] is False
        assert entry['NSPrivacyCollectedDataTypePurposes'] == [
            'NSPrivacyCollectedDataTypePurposeAppFunctionality']
    assert mac_manifest['NSPrivacyCollectedDataTypes'] == []
    assert ios_manifest['NSPrivacyAccessedAPITypes'] == mac_manifest['NSPrivacyAccessedAPITypes']
    assert len(mac_manifest['NSPrivacyAccessedAPITypes']) == 4
    for manifest in (ios_manifest, mac_manifest):
        assert manifest['NSPrivacyTracking'] is False
        assert manifest['NSPrivacyTrackingDomains'] == []
    assert target_privacy_manifest(REPLICA / 'iPad' / 'GenErikDJ.xcodeproj' / 'project.pbxproj', 'GenErikDJ') == ios
    assert target_privacy_manifest(REPLICA / 'Mac' / 'GenErikDJMac.xcodeproj' / 'project.pbxproj', 'GenErikDJStore') == mac
    generator_config = (REPLICA / 'Mac' / 'project.yml').read_text()
    assert '- path: PrivacyInfo.xcprivacy' in generator_config
    assert '../iPad/PrivacyInfo.xcprivacy' not in generator_config
    consent = (REPLICA / 'Sources' / 'TDJInterface' / 'SharedAnalysisSettings.swift').read_text()
    for wording in ('song sections and landmarks', 'automatic cue suggestions locally',
                    'does not turn on contributions', 'links each intake record to your iCloud account',
                    'no audio files', 'full song structures', 'does not remove earlier contributions'):
        assert wording in consent, wording
    print('PASS: iOS linked User ID + Other Data Types, Mac empty collection list, app functionality only, '
          'required reasons preserved, exact target resource paths, generator configuration, consent disclosures.')


if __name__ == '__main__':
    main()
