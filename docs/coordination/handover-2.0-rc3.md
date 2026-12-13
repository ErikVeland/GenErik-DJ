# GenErik DJ 2.0 RC 3

`v2.0.0-rc.3` marks the source for signed iPad test build 346. The app reports version 2.0.0 and enables developer controls. [Build record](../testing/builds/346.json) · [RC 2 notes](handover-2.0-rc2.md)

## Changes since RC 2

- Play from a parked saved loop blends in matching prepared Key Lock audio when it arrives. The deck keeps the current loop position during the blend. [Saved-loop Play evidence](fidelity-1.5.1.md#r994-prepared-audio-that-arrives-after-play-from-a-parked-loop)
- The host replay covers 192 synced starts with an audible peer. It verifies peer audio continuity and documents the remaining Loop Out difference. [Two-deck replay](fidelity-1.5.1.md#r994-synced-saved-loop-play-with-a-running-peer)
- The rekordbox capture tool checks the expected XML against native track identity and verifies requested average BPM changes in the database. [rekordbox fixture evidence](external-library-sync-2.0.md#compare-expected-rekordbox-read-back-and-native-identity)

## Verification

Build 346 passed signature, embedded framework and archive checksum checks. Its app source digest matches build 345. [Build 345 record](../testing/builds/345.json)

The native renderer check and 64 host fixture tests for rekordbox, Traktor Pro and Serato passed. The 40-case TDJ1 rubric records 37.00 match points, 15.60 difference points and 47.40 unverified points. [Build 345 fidelity benchmark](fidelity-1.5.1.md#13-december-build-345-source-benchmark)

## Public release gates

- Complete the TDJ1 comparisons and resolve the saved-loop Play timing differences. [Stereo Play](fidelity-1.5.1.md#r994-stereo-music-on-play-from-a-parked-loop) · [Two-deck Play](fidelity-1.5.1.md#r994-synced-saved-loop-play-with-a-running-peer)
- Confirm edits to the same existing tracks in both directions after each vendor app restarts. Verify writable access through the iPad file provider. [Vendor acceptance](external-library-sync-2.0.md#acceptance)
- Verify audio, touch and sustained performance on the 2017 A10X iPad Pro after the remaining work. [Physical acceptance](release-gates.md)
