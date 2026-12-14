# GenErik DJ 2.0 RC 6

RC 6 was first signed as iPad test build 356 from source `c5cd8e32`. It combines the build 355 feature line with the separate Sync, Loop Off and Stutter work. The app reports version 2.0.0 and enables developer controls. Build 359 is on the A10X for the Z1 comparison. The latest signed follow-up is build 365. Public release approval remains open. [Build 356](../testing/builds/356.json) · [Build 359](../testing/builds/359.json) · [Build 363](../testing/builds/363.json) · [Build 364](../testing/builds/364.json) · [Build 365](../testing/builds/365.json)

## Included work

| Workflow | Changes and evidence |
| --- | --- |
| Two-deck transitions | Live Sync keeps the selected source frame on the first press and reports the deck's phase after a waveform drop or Hot Cue. Cold synced Play retains its intended clock and source position. The full host replay covers fader travel, a cold load, synced entry, master and isolated headphones. [Sync comparisons](fidelity-1.5.1.md#first-live-sync-press-with-a-playing-synced-peer) · [Indicator checks](fidelity-1.5.1.md#sync-indicator-during-waveform-motion-and-hot-cue-recall) · [Two-deck evidence](completion-programme.md#build-352-host-mix-replay) |
| Loops and touch | A synced ordinary Loop Off can prepare a crossfade before its beat. A quick two-finger lift can end the loop. Stutter retains its rate through a shared tempo change and restores an existing loop at touch start. Loop Off ends the held slice and protects the handoff through cold reads. [Loop Off](fidelity-1.5.1.md#time-stretched-key-lock-at-synced-loop-off) · [Stutter](fidelity-1.5.1.md#rendered-fractional-stutter-boundaries) |
| Stripe and Key Lock | Prepared reference audio handles the scheduled stripe entry before it blends back to live Key Lock. The merged renderer shares preparation with grid reset and Loop Off. It keeps the saved-loop cache, timing and prepared Freeze paths. [Stripe audio](fidelity-1.5.1.md#r994-prepared-reference-audio-for-spectral-stripe-jumps) · [Saved-loop Play](fidelity-1.5.1.md#r994-synced-saved-loop-play-with-a-running-peer) |
| Live display | **Settings → Layout & Touch → Mixing hints** hides automatic labels, cue ribbons and ending prompts. Section colours have their own setting. [Build 353](../testing/builds/353.json) |
| Idle Music preparation | When both decks stop, the app restores missing waveform PCM and prepares sections for loaded tracks. Build 354 restored both PCM caches. Build 355 saved nine sections for Inspector Norse, and Erik confirmed its section colours on the iPad. Demon Beat's visual check remains open. [Build 354](../testing/builds/354.json) · [Build 355](../testing/builds/355.json) |
| External library sync | The shared foundation includes stable links, reviewed changes, adaptive beat grids, recovery and read-back. Developer workflows cover linked rekordbox and Traktor Pro preparation and playlists. The Serato tools check captures, tag-only edits and saved loops. The candidate also adds a separate rekordbox XML export comparator. [Current support](external-library-sync-2.0.md#current-support) · [Rekordbox comparator](external-library-sync-2.0.md#compare-a-rekordbox-export) |

The [request ledger](requests.md) records each change and its evidence. The [workflow plan](../superpowers/plans/2026-12-10-full-fidelity-2-0-plan.md#start-with-complete-workflows) records the order for the remaining work.

## Verification

The archived app matches the recorded source and archive hashes. The code signature and embedded framework paths passed verification. The candidate is ready for installation on the test iPad.

The 59 rekordbox tests and eight Serato read-back tests passed. All 95 changed Python and shell scripts passed syntax checks. The tracked repository check found ten existing absolute paths to local TDJ1 analysis captures. The candidate handover links resolve.

## Signed follow-ups

Build 358 applies the bar grid to new automatic section colours and intelligent markers. It also recalls the saved hot cue during an active loop. The host replay verified the cue positions and loop state. The A10X check for the freeze remains open. [Build 358](../testing/builds/358.json)

Build 359 aligns saved section colours to the displayed bars and uses a more saturated palette. Build 360 keeps saved loop bounds and leaves the loop off on relaunch. Build 361 limits iPad deck selection to the LOAD handle. Build 362 reuses decoded opening audio on a cold load. Its two-deck cue and recording rehearsals passed on the Mac. [Current workflow evidence](tdj1-performance-2.0.md)

Build 363 keeps a selected loop when Play arrives during stream preparation. A second Play cancels the pending start. The Mac two-deck transition and live Hot Cue replay passed on its source. The five-minute recording rehearsal saved every captured frame without a missed deadline. [Cold-loop Play](tdj1-performance-2.0.md#play-after-a-cold-loop-selection) · [Five-minute rehearsal](tdj1-performance-2.0.md#build-363-five-minute-rehearsal)

Build 364 shows the BPM used to rank the iPad recommendation list. It uses the master BPM for a playing synced reference and the source BPM otherwise. The candidate ordering follows R638. [Build 364](../testing/builds/364.json) · [Recommendation check](tdj1-performance-2.0.md#recommendation-tempo-while-mixing)

Build 365 opens the selected Music track while the saved workspace loads. The first-load Mac test kept the saved identity and cue and played the queued track. The paired cold-launch timing remains open. [Build 365](../testing/builds/365.json) · [Startup evidence](tdj1-performance-2.0.md#first-music-track-after-launch)

## Public release gates

- Resolve R1046. Erik reported a freeze when he pressed a hot cue while Inspector Norse played on A10X build 355. Build 363 passed a Mac replay with one cold cue and all 127 standard renderer slots in use before the second pad. The Inspector Norse device retest remains open. [Device report](../testing/builds/355.json) · [Mac pressure replay](tdj1-performance-2.0.md#live-hot-cue-under-renderer-pressure)
- Compare one complete transition with TDJ1 on the A10X using the original Z1. Check touch response, beat and bar placement, and audio continuity. Then run the sustained rehearsal. Erik reported that the short mix on build 351 ran cleanly. [Transition and rehearsal](completion-programme.md#next-on-the-a10x)
- Recheck the open TDJ1 differences. These include parked-loop pre-roll, live Key Lock audio and the first Play position after relaunch. The reviewed build 363 score records 39.40 match points, 15.60 difference points and 45.00 unverified points. Check the replay findings on the A10X before changing the saved-position behaviour. [Reviewed score](fidelity-1.5.1.md#14-december-build-363-session-position-review)
- Verify edits in both directions on the same existing track after each vendor app restarts. Verify writable access through the iPad file provider. [Vendor gates](external-library-sync-2.0.md#acceptance)
