#!/usr/bin/env python3
"""Prove a signed app contains its real statically linked engine, not merely a resource.

Release exports may strip local symbols. A matching UUID dSYM gives function addresses;
this check reads those addresses from the actual signed executable's Mach-O __text sections.
No code runs on the audio device; this checks packaging, not playback or hardware latency.
"""
import argparse
import hashlib
import plistlib
from pathlib import Path
import re
import struct
import subprocess

NATIVE = (
    'tdj_engine_create', 'tdj_engine_destroy', 'tdj_render', 'tdj_render_device_buses',
    'tdj_render_recorded_buses', 'tdj_submit', 'tdj_submit_hardware_mixer',
    'tdj_hardware_completed_command', 'tdj_hardware_failed_command', 'tdj_read_headphone_cues',
    'tdj_read_snapshot', 'tdj_asset_create', 'tdj_asset_open_stream', 'tdj_asset_open_decoder',
    'tdj_asset_request_prepare', 'tdj_asset_service', 'tdj_native_source_render',
    'tdj_stream_render_read_stereo', 'tdj_stream_plan', 'tdj_keylock_create',
    'tdj_keylock_sample_stream', 'tdj_sync_set_beat_lock', 'tdj_beatgrid_validate',
    'tdj_loop_recorder_prepare', 'tdj_recording_create', 'tdj_recording_read',
    'tdj_stem_mix_set', 'tdj_stem_sends_set', 'tdj_external_input_mix', 'tdj_preview_push',
    'tdj_pattern_set', 'tdj_master_meter_read', 'tdj_asset_create_stems',
)
CPU = {0x0100000c: 'arm64', 0x01000007: 'x86_64'}


def tool(name, *args):
    return subprocess.check_output(['xcrun', name, *map(str, args)], text=True)


def uuids(path):
    return {arch: uuid for uuid, arch in re.findall(r'UUID: ([0-9A-Fa-f-]{36}) \(([^)]+)\)', tool('dwarfdump', '--uuid', path))}


def text_sections(path):
    data = path.read_bytes()
    magic = int.from_bytes(data[:4], 'big')
    if magic in (0xcafebabe, 0xcafebabf):
        count = struct.unpack_from('>I', data, 4)[0]
        wide = magic == 0xcafebabf
        fmt = '>IIQQII' if wide else '>IIIII'
        entries = [struct.unpack_from(fmt, data, 8 + n * struct.calcsize(fmt)) for n in range(count)]
        offsets = [entry[2] for entry in entries]
    else:
        offsets = [0]
    result = {}
    for offset in offsets:
        header = struct.unpack_from('<IIIIIIII', data, offset)
        if header[0] != 0xfeedfacf or header[1] not in CPU:
            raise ValueError('Unsupported Mach-O slice')
        arch = CPU[header[1]]
        pos = offset + 32
        for _ in range(header[4]):
            cmd, size = struct.unpack_from('<II', data, pos)
            if cmd == 0x19:
                nsects = struct.unpack_from('<I', data, pos + 64)[0]
                for n in range(nsects):
                    section = struct.unpack_from('<16s16sQQIIIIIIII', data, pos + 72 + n * 80)
                    name, segment, addr, length, fileoff = section[:5]
                    if name.rstrip(b'\0') == b'__text' and segment.rstrip(b'\0') == b'__TEXT':
                        result[arch] = (addr, data[offset + fileoff:offset + fileoff + length])
            pos += size
    return result


def symbol_table(path, arch):
    symbols = {}
    for line in tool('nm', '-arch', arch, path).splitlines():
        m = re.fullmatch(r'([0-9a-fA-F]+) [Tt] (\S+)', line.strip())
        if m:
            symbols[m[2]] = int(m[1], 16)
    return symbols


def function_probe(text, symbol, arch):
    start, body = text
    offset = symbol - start
    if not 0 <= offset < len(body) - 32:
        raise ValueError(f'{arch}: function address not in actual executable __TEXT,__text')
    probe = body[offset:offset+32]
    if len(set(probe)) < 3 or (arch == 'arm64' and probe[:4] == bytes.fromhex('c0035fd6')) or (arch == 'x86_64' and probe[0] == 0xc3):
        raise ValueError(f'{arch}: empty/return-only engine code probe')
    return probe


def verify(app, dsym=None, archive_app=None, expected_archs=None):
    app = Path(app)
    mac = (app/'Contents/Info.plist').is_file()
    bundle = app/'Contents' if mac else app
    root = bundle/'MacOS' if mac else bundle
    info = plistlib.loads((bundle/'Info.plist').read_bytes())
    exe = root/info['CFBundleExecutable']
    app_uuid = uuids(exe)
    expected = set(expected_archs or (('arm64','x86_64') if mac else ('arm64',)))
    if set(app_uuid) != expected:
        raise ValueError(f'Wrong app slices: {sorted(app_uuid)}, expected {sorted(expected)}')
    reference = exe
    if dsym:
        reference = Path(dsym)/'Contents/Resources/DWARF'/info['CFBundleExecutable']
        if uuids(reference) != app_uuid:
            raise ValueError('dSYM UUID mismatch: cannot prove stripped app linkage')
    sections = text_sections(exe)
    if set(sections) != expected:
        raise ValueError('Missing actual executable text section/slice')
    archived_sections = None
    if archive_app:
        archived = Path(archive_app)/('Contents/MacOS' if mac else '')/info['CFBundleExecutable']
        if uuids(archived) != app_uuid:
            raise ValueError('Signed export/archive UUID mismatch')
        archived_sections = text_sections(archived)
    subprocess.run(['/usr/bin/codesign','--verify','--deep','--strict',str(app)],check=True)
    framework = bundle/'Frameworks/whisper.framework'/'whisper'
    if not framework.is_file() or set(uuids(framework)) != expected:
        raise ValueError('Whisper dynamic framework absent/wrong CPU slices')
    for arch in sorted(expected):
        symbols = symbol_table(reference, arch)
        names = {name for name in symbols if name.startswith('_tdj_')}
        missing = {'_'+name for name in NATIVE} - names
        if missing:
            raise ValueError(f'{arch}: missing native engine functions {sorted(missing)}')
        probes = []
        for name in NATIVE:
            address = symbols['_'+name]
            probe = function_probe(sections[arch], address, arch)
            if archived_sections is not None and probe != function_probe(archived_sections[arch], address, arch):
                raise ValueError(f'{arch}: signed export differs from archive engine text at {name}')
            probes.append(probe)
        if len(set(probes)) < len(NATIVE)//2:
            raise ValueError(f'{arch}: engine functions look like identical stubs')
        # Authored multistem and offline phrase routines are live code in the package.
        swift_families = ('SampleTransportC10setStemMix', 'VocalPhraseRecognizerO6refine', 'VocalPhraseRecognizerO11monoSamples')
        if not mac:
            swift_families += ('TraktorStemMixV6packed', 'SpleeterVocalMaskC6vocals', 'LiveStemExperimentC6select')
        for family in swift_families:
            matches = [value for name,value in symbols.items() if family in name]
            if not matches:
                raise ValueError(f'{arch}: missing Swift runtime family {family}')
            function_probe(sections[arch], matches[0], arch)
        linked = tool('otool','-arch',arch,'-L',exe)
        for dependency in ('AVFoundation.framework','AudioToolbox.framework','Accelerate.framework','CoreMIDI.framework','@rpath/whisper.framework/'):
            if dependency not in linked:
                raise ValueError(f'{arch}: missing linked framework {dependency}')
        runtime = tool('otool','-arch',arch,'-l',exe)
        expected_rpath = '@executable_path/../Frameworks' if mac else '@executable_path/Frameworks'
        if expected_rpath not in runtime:
            raise ValueError(f'{arch}: missing runtime framework search path')
        exported = symbol_table(framework,arch)
        for name in ('_whisper_init_from_file_with_params','_whisper_full','_whisper_free'):
            if name not in exported:
                raise ValueError(f'{arch}: missing Whisper native framework export {name}')
        print(f'{arch}: app UUID {app_uuid[arch]}, {len(names)} tdj native text symbols; {len(NATIVE)} required non-stub code probes; '
              f'engine probe SHA256 {hashlib.sha256(b"".join(probes)).hexdigest()}; Swift families {len(swift_families)}, '
              'audio/MIDI dependencies and real Whisper exports verified; signed framework and app verified', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('app', type=Path)
    parser.add_argument('--dsym', type=Path, help='Matching archive/app dSYM (mandatory for stripped exports)')
    parser.add_argument('--archive-app', type=Path, help='Compare signed export native code probes byte-for-byte with archive')
    args = parser.parse_args()
    verify(args.app,args.dsym,args.archive_app)
