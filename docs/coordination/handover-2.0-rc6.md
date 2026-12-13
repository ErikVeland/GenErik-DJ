# GenErik DJ 2.0 RC 6

RC 6 is signed iPad test build 356 from source `c5cd8e32`. It combines the build 355 feature line with the separate Sync, Loop Off and Stutter work. The app reports version 2.0.0 and enables developer controls. Build 355 remains on the iPad. Public release approval remains open. [Build record](../testing/builds/356.json) · [RC 5 notes](handover-2.0-rc5.md)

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

## Signed follow-up

Build 358 applies the bar grid to new automatic section colours and intelligent markers. It also recalls the saved hot cue during an active loop. The host replay verified the cue positions and loop state. The A10X check for the freeze remains open. [Build 358](../testing/builds/358.json)

## Public release gates

- Resolve R1046. Erik reported a freeze when he pressed a hot cue while Inspector Norse played on A10X build 355. RC 6 has no device result for this action. [Device report](../testing/builds/355.json)
- Compare one complete transition with TDJ1 on the A10X using the original Z1. Check touch response, beat and bar placement, and audio continuity. Then run the sustained rehearsal. Erik reported that the short mix on build 351 ran cleanly. [Transition and rehearsal](completion-programme.md#next-on-the-a10x)
- Recheck the open TDJ1 differences. These include parked saved-loop Play pre-roll, loop state after relaunch and live Key Lock audio. The last complete 40-case benchmark used build 349 source and recorded 37 match points, 18 difference points and 45 unverified points. [Benchmark](fidelity-1.5.1.md#13-december-build-349-source-benchmark)
- Verify edits in both directions on the same existing track after each vendor app restarts. Verify writable access through the iPad file provider. [Vendor gates](external-library-sync-2.0.md#acceptance)
