# GenErik DJ 2.0 RC 1

`v2.0.0-rc.1` marks the source for signed iPad build 340. The app reports version 2.0.0 and enables developer controls. [Build record](../testing/builds/340.json)

## Included in this build

- Late prepared audio can join a held saved loop or the Flux return. [TDJ1 comparison](fidelity-1.5.1.md#r994-prepared-audio-at-the-flux-handoff)
- rekordbox review covers keys, beat grids, Hot Cues, memory cues and saved loops for linked tracks. It also covers order and folder placement for linked playlists. [Rekordbox review](external-library-sync-2.0.md#current-support)
- Traktor Pro review covers keys, fixed beat grids, cues and saved loops. It also covers linked playlist order. [Traktor Pro review](external-library-sync-2.0.md#r994-traktor-pro-nml-qualification)
- The Serato tools compare crate captures and check saved-loop edits against stable track IDs. [Serato qualification](external-library-sync-2.0.md#r994-serato-sqlite-qualification)

## Verification

All 62 focused Swift tests and 109 focused Python tests passed. The saved app passed signature, framework and checksum checks. [Build record](../testing/builds/340.json)

The repository check found ten broken absolute paths in older TDJ1 analysis notes. The release notes and build record links passed the check.

## Public release gates

- Restart each vendor app and verify changes to the same existing records in both directions. Serato tag edits must preserve the encoded audio bytes. [Vendor acceptance](external-library-sync-2.0.md#acceptance)
- Complete the open TDJ1 comparisons, including the remaining saved-loop cases. The weighted baseline records 37.00 matching points for build 335 source. [Fidelity benchmark](fidelity-1.5.1.md#13-december-build-335-source-benchmark)
- After the remaining work, verify sound, touch and sustained performance on the 2017 A10X iPad Pro. [Physical acceptance](release-gates.md)
