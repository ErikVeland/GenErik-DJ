# GenErik DJ 2.0 RC 4

`v2.0.0-rc.4` marks the source for signed iPad test build 349. The app reports version 2.0.0 and enables developer controls. [Build record](../testing/builds/349.json) · [RC 3 notes](handover-2.0-rc3.md)

## Changes since RC 3

- A streamed stripe jump keeps the bar selected at the tap. If preparation finishes after that bar, the jump starts when the destination is ready. [Stripe jump evidence](fidelity-1.5.1.md#r994-cold-stripe-jumps-at-the-requested-bar)
- Prepared saved-loop audio follows the reference Play clock at higher output rates. This includes the opening of long loops. An exact Loop Out read wraps to Loop In. [Play phase](fidelity-1.5.1.md#r994-reference-sample-phase-during-parked-loop-play) · [Prepared openings and wraps](fidelity-1.5.1.md#r994-prepared-loop-openings-on-the-play-clock)
- The Traktor Pro capture tool checks a selected cue or loop clear and restore on an existing track. The fixture checks covered both operations. [Traktor fixture evidence](external-library-sync-2.0.md#check-an-explicit-traktor-cue-or-loop-change)

## Verification

Build 349 passed signature, embedded framework and archive checksum checks. The native renderer check, 20 Swift stripe cases and 18 Traktor capture tests passed.

In 12 paired stripe replays, all three late jumps started within two output frames of TDJ1 once the destination was ready. The peer deck matched uninterrupted playback sample for sample. The nine other cases reproduced their previous GenErik PCM byte for byte. [Stripe jump evidence](fidelity-1.5.1.md#r994-cold-stripe-jumps-at-the-requested-bar)

## Public release gates

- Complete the remaining TDJ1 comparisons and resolve the saved-loop Play pre-roll difference. [TDJ1 benchmark and stereo Play](fidelity-1.5.1.md#r994-stereo-music-on-play-from-a-parked-loop)
- Verify two-way edits to existing tracks after rekordbox, Traktor Pro and Serato restart. Verify writable access through the iPad file provider. [Vendor acceptance](external-library-sync-2.0.md#acceptance)
- Verify audio, touch and sustained performance on the 2017 A10X iPad Pro after the remaining work. Physical acceptance stays deferred. [Physical acceptance](release-gates.md)
