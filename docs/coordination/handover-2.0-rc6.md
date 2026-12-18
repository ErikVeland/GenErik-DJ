# GenErik DJ 2.0 RC 6

**Build 394**, from app source `aa6727c1`, is the latest RC 6 test app installed on the A10X. RC 6 started with signed iPad test build 356 and reports version 2.0.0 with developer controls enabled. [Current installation](../testing/builds/394.json) · [Original RC build](../testing/builds/356.json)

Erik reported a clean, paired two-deck mix on build 377 and TDJ1 with the original Z1. The Inspector Norse Hot Cue freeze did not recur. Erik signed off the FX drawers on build 379 and Deck B waveform visibility on build 380. Frame pacing with both decks playing, visual Pause feedback and first Play latency remain open. [Physical results](tdj1-performance-2.0.md)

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

Build 382 passed 17 focused Mac checks for waveform timing and alignment, 37 frozen benchmark tests and six review tests. The complete Mac transition passed and its 477,568-frame AIFF matched build 377 byte for byte. The current rubric records 16 matches, 7 differences and 17 unverified cases. [Build 382 transition](tdj1-performance-2.0.md#build-382-full-transition-replay) · [Current rubric](fidelity-1.5.1.md#16-december-build-382-source-benchmark)

The five-minute Release Mac rehearsal on build 382 source also passed. It saved all 14,400,000 stereo frames and had zero audio and control deadline misses. The A10X sustained set remains open. [Build 382 rehearsal](tdj1-performance-2.0.md#build-382-five-minute-rehearsal)

Build 382 also passed 37 simulated audio-route and recording-recovery cases. It recovered two quiet interrupted recordings byte for byte at 44.1 and 48 kHz. Physical interruption and recording recovery still need the A10X. [Build 382 recovery](tdj1-performance-2.0.md#build-382-output-and-recording-recovery)

Build 368's source and archived app hashes match the build record. Its code signature and embedded frameworks passed verification. iPadOS accepted launch on 14 December.

The build 368 source passed the full Mac transition, three distinct live Hot Cue recalls and the five-minute two-deck rehearsal. The rehearsal saved all 14,400,000 captured stereo frames, with zero audio and control deadline misses. The reviewed rubric has 16 matches, 7 differences and 17 unverified cases. [Transition and score](fidelity-1.5.1.md#14-december-build-368-source-benchmark) · [Sustained rehearsal](tdj1-performance-2.0.md#build-368-five-minute-rehearsal)

The signed build 375 source passed the 37 frozen Mac tests and six review tests. All 12 archived reference probe groups completed. Its review retains the same 16 matches, 7 differences and 17 unverified cases. [Build 375 evidence](fidelity-1.5.1.md#14-december-build-375-source-benchmark)

Build 375 source also passed the five-minute Mac rehearsal with zero audio or control deadline misses. It saved all 14,400,000 captured frames with no recording drops or interior silence. The sustained physical run remains open. [Five-minute result](tdj1-performance-2.0.md#build-375-five-minute-rehearsal)

On the initial build 356 candidate, 59 rekordbox tests and eight Serato read-back tests passed. All 95 changed Python and shell scripts passed syntax checks. That check found ten existing absolute paths to local TDJ1 analysis captures.

## Signed follow-ups

Build 358 applies the bar grid to new automatic section colours and intelligent markers. It also recalls the saved hot cue during an active loop. The host replay verified the cue positions and loop state. The A10X check for the freeze remains open. [Build 358](../testing/builds/358.json)

Build 359 aligns saved section colours to the displayed bars and uses a more saturated palette. Build 360 keeps saved loop bounds and leaves the loop off on relaunch. Build 361 limits iPad deck selection to the LOAD handle. Build 362 reuses decoded opening audio on a cold load. Its two-deck cue and recording rehearsals passed on the Mac. [Current workflow evidence](tdj1-performance-2.0.md)

Build 363 keeps a selected loop when Play arrives during stream preparation. A second Play cancels the pending start. The Mac two-deck transition and live Hot Cue replay passed on its source. The five-minute recording rehearsal saved every captured frame without a missed deadline. [Cold-loop Play](tdj1-performance-2.0.md#play-after-a-cold-loop-selection) · [Five-minute rehearsal](tdj1-performance-2.0.md#build-363-five-minute-rehearsal)

Build 364 shows the BPM used to rank the iPad recommendation list. It uses the master BPM for a playing synced reference and the source BPM otherwise. The candidate ordering follows R638. [Build 364](../testing/builds/364.json) · [Recommendation check](tdj1-performance-2.0.md#recommendation-tempo-while-mixing)

Build 365 opens the selected Music track while the saved workspace loads. The first-load Mac test kept the saved identity and cue and played the queued track. The paired cold-launch timing remains open. [Build 365](../testing/builds/365.json) · [Startup evidence](tdj1-performance-2.0.md#first-music-track-after-launch)

Build 366 applies channel EQ and Filter after the deck FX rack. The Mac comparison preserved the master, cue and recording through a simulated same-port restart with a buffered Delay tail. Build 367 makes suggested landmarks and promoted Hot Cues use the displayed bar after a grid edit. Build 368 recovers complete frames left after an interrupted take. The Mac fault check recovered all 8,192 frames byte for byte. [Build 366](../testing/builds/366.json) · [Build 367](../testing/builds/367.json) · [Recording recovery](tdj1-performance-2.0.md#recover-a-recording-after-an-app-stop)

Build 369 makes the suggested first downbeat follow the edited bar in the Sections editor and when promoted to a Hot Cue. Build 370 also aligns newly created automatic Hot Cues with the displayed section bars when it loads a saved arrangement. [Build 369](../testing/builds/369.json) · [Build 370](../testing/builds/370.json) · [Cached cue evidence](tdj1-performance-2.0.md#automatic-hot-cues-from-saved-sections)

Builds 371 to 373 keep cue names, colours and cleared slots through section preparation. Build 374 removes the full Music catalogue scan from the live recommendation lookup. Build 375 keeps the detail waveform in step after a nearby live Hot Cue. The full Mac transition on build 375 source saved 477,568 frames with zero drops and matched the build 373 recording byte for byte. [Browser timing](tdj1-performance-2.0.md#ready-the-recommendation-seed-without-scanning-the-catalogue) · [Waveform replay](tdj1-performance-2.0.md#waveform-position-after-a-nearby-hot-cue)

Builds 376 and 377 corrected the recording name field and loop display, discarded silent takes and brightened loop edges. Build 378 moved Music waveform presentation ahead of playback preparation. Builds 379 and 380 fixed the FX drawer overlap and the Deck B waveform handoff. Builds 381 and 382 reduce live UI work. The latest report measures display callbacks separately for one and multiple scrolling waveforms. [Current iPad work](tdj1-performance-2.0.md#build-381-one-deck-and-two-deck-playback)

Build 392 follows TDJ1's first-move anchor for a playing waveform and reveals a prepared local Music waveform while audio opens. The archive and host checks passed. The A10X accepted launch. Throw feel and time to cue need a normal mix on the iPad. [Throw evidence](tdj1-performance-2.0.md#latch-the-waveform-on-the-first-move) · [Music evidence](tdj1-performance-2.0.md#show-the-saved-music-waveform-during-audio-opening)

Build 393 shortens the PCM wait before the incoming Music deck can cue and play. Host checks passed for audible cue on Deck B and continuous master audio on Deck A. The A10X accepted launch. The time saved on the iPad remains open. [Cue and Play evidence](tdj1-performance-2.0.md#get-the-incoming-music-deck-ready-for-cue-and-play)

Build 394 records Music selection, Play and the first Deck B cue signal sent to the original Z1 output bus. The host timing and route continuity checks passed. The A10X accepted launch. The next normal mix can supply the iPad timing. [Timing evidence](tdj1-performance-2.0.md#time-the-music-load-to-z1-headphone-cue)

## Saturday 19 December live set

Build 395 was the Saturday candidate. The tag `saturday-rc-395` identifies its signed source on `feature/r994-release-2.0-rc6`. Build 395 installed and launched on the A10X. Its signature and package checks passed, and its profile covers the set. Erik lifted the freeze until development and testing are complete. See the [current build](README.md). Use the original iPad Traktor DJ 1.6.8.67 as the live fallback. Keep the saved, signed build 394 for GenErik DJ rollback. [Build 395 record](../testing/builds/395.json) · [Build 394 record](../testing/builds/394.json)

The five-minute Mac playback and recording rehearsal passed on build 394 source. It completed 28,126 audio callbacks and 15,000 control batches with zero deadline misses. The recorder saved all 14,400,000 frames with zero drops or silent gaps inside the take. The full transition replay preserved Deck A's output through the load and three Hot Cue recalls. Its recording matched build 382 byte for byte. Evidence is in `TestBuilds/r1090-saturday-394/`. [Build record](../testing/builds/394.json)

Build 395 keeps an audible scratch voice during a throw in both directions on playing and stopped decks. The Mac replay kept the other deck sample-identical during the throws. The recorded Z1 transition matched build 394 byte for byte. Physical throw feel and a sustained set through the physical Z1 remain unverified. [Throw evidence](tdj1-performance-2.0.md#scratch-audio-during-a-waveform-throw)

At the booth, confirm **Z1 · Auto** under **Output** in the Sound panel. Use downloaded tracks.

## Public release gates

1. Repeat the two-deck transition on the current A10X candidate with the original Z1. Check the first Play, frame pacing and Pause feedback. Recheck the first section colour boundary and follow with the sustained set and interruption checks. [Transition and rehearsal](completion-programme.md#next-on-the-a10x)
2. Close the remaining TDJ1 rubric cases and record Erik's decisions on behaviours that differ. Keep the results tied to the source that ran. [Reviewed score](fidelity-1.5.1.md#16-december-build-382-source-benchmark)
3. Qualify rekordbox, Traktor Pro and Serato in that order. For each exact vendor version, update one existing entry in both directions, verify the same entry after the vendor app restarts and prove writable access through the iPad file provider. The first test needs a disposable signed-in rekordbox collection and its native export. [Vendor gates](external-library-sync-2.0.md#acceptance) · [First native rekordbox test](../testing/rekordbox-roundtrip.md#first-native-check-with-one-hot-cue)
4. Obtain Erik's final release approval after the physical, fidelity and vendor gates pass. [Release plan](../superpowers/plans/2026-12-10-tdj1-release-plan.md)

### Unverified cases on build 375

| Cases | Evidence needed to close them |
| --- | --- |
| A01, W04, W05, B03, M04, M05, S01 | Paired two-deck transition and control overlap. Compare streamed seek and loop continuity, final control results, physical touch, displayed frames, load protection, matched mixer and FX signals, and original Z1 master and cue routing. Include Key Lock and Freeze. |
| A04, A05, S04 | Paired sustained set and output interruption. Retain the performance report, recording and tracklist. Check reconnect, continued playback and a disposable interrupted recording on the device. |
| B05 | Compare a cold start with the same catalogue. Time the first visible library rows, usable waveform and audible Play in both apps. |
| P01, P02, P03, P04 | Compare automatic tempo, key, downbeat and energy against build-identified TDJ1 results on identical labelled audio. |
| P05 | Recover the original 5,999-entry NML used for R843. Match its retained hash before comparing the import. |
| S05 | Compare backup restore, preparation conflict and contextual help in both apps from the same starting state. |

### Confirmed differences on build 375

| Cases | Current behaviour and open decision |
| --- | --- |
| A03 | GenErik preserves all reports in the length-prefixed Z1 burst. TDJ1 repeats the first report and drops the later control events. Verify physical Z1 timing and contact release during the paired A10X run. [Z1 input and Hot Cue pressure](tdj1-performance-2.0.md#build-368-live-control-pressure) |
| T04 | GenErik retains the exact frame on Stop. TDJ1 rounds to 1/4,096 of a beat. Retain the existing Stop requirement until Erik records the release decision. |
| T05 | R1048 keeps each Hot Cue at its saved destination and exits an active loop for cues outside it. TDJ1 sends those cues to Loop In. Erik reported that the Inspector Norse freeze did not recur on build 377. Keep parked-loop pre-roll in the paired transport comparison. |
| W03 | GenErik shapes the waveform by band and available stems. TDJ1 draws cached plot tiles. Review performance readability against the accepted waveform contract on the paired iPad mix. [Waveform clarity](../../ARCHITECTURE.md#waveform-clarity) |
| B04 | GenErik resumes the saved source frame and leaves the loop off. All 48 fresh archived TDJ1 launches start within five source frames of file start. Confirm cold relaunch before deciding the saved-position behaviour. |
| R04, R05 | GenErik learns from elapsed audible overlap and uses R638's ranking policy. TDJ1 counts display updates, and its top-ten order differs in all six shared catalogue scenarios. Compare a real catalogue and record Erik's decision on ranking and learning. [Recommendation comparison](fidelity-1.5.1.md#r994-paired-recommendation-order) |
