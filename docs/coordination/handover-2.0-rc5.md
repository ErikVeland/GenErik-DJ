# GenErik DJ 2.0 RC 5

`v2.0.0-rc.5` marks source `c9c72be4` for signed iPad test build 351. The app reports version 2.0.0 and enables developer controls. RC 5 uses the existing signed build. [Build record](../testing/builds/351.json) · [RC 4 notes](handover-2.0-rc4.md)

## Changes since RC 4

- A queued stripe jump on a fixed grid can crossfade into its selected bar. The outgoing audio stays audible while the destination prepares. [Stripe crossfade](fidelity-1.5.1.md#r994-continuous-stripe-crossfade-before-the-bar)
- The crossfade uses a prepared spectral Key Lock voice when it arrives in time. The destination still reaches the selected source frame at the bar. [Spectral crossfade](fidelity-1.5.1.md#r994-spectral-key-lock-stripe-crossfade)

## Verification

The saved app passed signature, framework path and checksum checks. The app source digest matches the build record. The recorded host run passed all 68 focused cases across four Swift tests.

At 0.8× and 1.25×, all six ready fades started within one output frame of TDJ1. Eight mid-window fades matched the TDJ1 onset. With preparation withheld, all 24 cases reproduced build 350 PCM byte for byte. [Spectral crossfade](fidelity-1.5.1.md#r994-spectral-key-lock-stripe-crossfade)

In 12 stereo music replays, the peer deck matched uninterrupted playback and the seeking deck had no silent stereo frames. The live incoming Key Lock waveform still differs from TDJ1 at the same selected position. The offline reference-cache replay matched the incoming fade within 0.45% relative stereo RMS. [Musical phase comparison](fidelity-1.5.1.md#r994-spectral-stripe-phase-on-musical-pcm)

## Public release gates

- Verify reference-cache audio in the production stripe handoff. Resolve the saved-loop Play pre-roll and active-loop recall differences. [Fidelity evidence](fidelity-1.5.1.md#r994-weighted-baseline-for-20)
- Verify two-way edits to existing tracks after rekordbox, Traktor Pro and Serato restart. Verify writable access through the iPad file provider. [Vendor acceptance](external-library-sync-2.0.md#acceptance)
- Verify audio, touch and sustained performance on the 2017 A10X iPad Pro after the remaining work. Physical acceptance stays deferred. [Physical acceptance](release-gates.md)
