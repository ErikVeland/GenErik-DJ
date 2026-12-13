# GenErik DJ 2.0 RC 2

`v2.0.0-rc.2` marks the source for signed iPad test build 344. The app reports version 2.0.0 and enables developer controls. [Build record](../testing/builds/344.json)

Signed build 340 remains the RC 1 archive. [RC 1 notes](handover-2.0-rc1.md)

## Changes since RC 1

- The deck keeps prepared Key Lock audio for two parked saved loops. [Saved-loop recall checks](fidelity-1.5.1.md#r994-reuse-prepared-audio-when-returning-to-a-memory-loop)
- Play from an armed parked loop uses matching prepared audio when it is ready. It keeps the selected source position and queued start time. [TDJ1 Play comparison](fidelity-1.5.1.md#r994-prepared-audio-on-play-from-a-parked-loop)
- Linked Traktor Pro tracks can show flexible beat grids for review. [Traktor Pro grid checks](external-library-sync-2.0.md#review-traktor-pro-flexible-beat-grids)
- The host Serato probe creates a disposable MP3 with an edited saved loop. It verifies protected tags and preserves every encoded audio byte. [Serato staging checks](external-library-sync-2.0.md#stage-a-saved-loop-edit-in-a-disposable-mp3)

## Verification

Build 344 passed signing, framework path and archive checksum checks. It uses the same app source as build 343. [Build 343 record](../testing/builds/343.json)

All 31 focused Serato tests passed. A historical MP3 preserved all 8,171 encoded MPEG frames. The read-back matched the edited loop and both synthetic database row IDs. [Serato staging checks](external-library-sync-2.0.md#stage-a-saved-loop-edit-in-a-disposable-mp3)

## Public release gates

- Restart rekordbox, Traktor Pro and Serato DJ Pro. Confirm edits to the same existing records in both directions. Verify access through the iPad file provider. [Vendor acceptance](external-library-sync-2.0.md#acceptance)
- Complete the remaining TDJ1 comparisons, including saved-loop recall. [Fidelity benchmark](fidelity-1.5.1.md#13-december-build-335-source-benchmark)
- After the remaining work, verify audio, touch and sustained performance on the 2017 A10X iPad Pro. [Physical acceptance](release-gates.md)
