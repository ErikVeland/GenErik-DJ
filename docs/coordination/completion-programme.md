# Remaining product work

The [request ledger](requests.md) controls scope. Follow the [iPad feedback loop](../testing/README.md).

## First test on the A10X

Use the current signed iPad build, the original Z1 and headphones. Use two decks in Mix mode. Record the build number and the first reproducible fault.

1. Play a prepared track on deck A. Sweep the Z1 crossfader to both ends and back. Check that A returns immediately from the B end without a restart. Listen for crackle.
2. Keep deck A playing. Load a long, uncached and unanalysed track on deck B. Check that the master stays clean, the waveform stays steady and Play responds promptly.
3. During the load, repeat the crossfader sweep. Check that each touch still responds.
4. Return the crossfader to A. Cue B in the Z1 headphones and start it with Sync on. If B has no usable grid, check that the app shows this. Use a track with a valid grid to check the synced entry.
5. Check that B enters on the expected beat. Blend it into the master. Check that the master and headphone feeds stay independent.
6. Fix the first reproducible blocker. Repeat the complete mix on the next build.

See the [original live-test feedback](live-test-144.md) and [long-track load checks](live-waveform-continuity.md).

### 13 December 2026 baseline

The A10X iPad was absent from the initial Mac device list. After Erik connected it, Xcode paired it. The first transfer timed out. The retry installed and launched [signed build 351](../testing/builds/351.json) at 19:22 AEST. Erik reported that the two-deck mix ran cleanly. The sustained set remains open.

Seven focused Mac tests passed on checkout source `8bd027e6`. All seven cold-load variants kept deck A's master and headphone samples equal to the uninterrupted control. The Z1 channel mapping, crossfader return and synced starts also passed in host fixtures. Log: `TestBuilds/r155-build-351-mix/host-checkout.log`. These tests use a newer checkout than the signed app.

The first mix did not expose a playback blocker. Erik requested a switch for mixing hints and reported incomplete waveform colour on two tracks. See R1043 and R1044 in the [request ledger](requests.md).

### Build 352 host mix replay

The host replay runs at 48 kHz on the source of [signed build 352](../testing/builds/352.json). It uses Z1 input reports, a continuous signal on deck A and a cold, unanalysed 20-minute track on deck B.

The master matched the independent deck A control through the fader sweeps, the cold load and the synced entry. Deck B started at output frame 96,000. The endpoint and headphone cue assertions passed. The expected two-deck sum at the centre differed by 0.15323 peak sample amplitude on build 352 source.

All seven focused cold-load variants and the Z1 channel-label check passed. The build 359 replay measured a centre mix error of 0.00000003, below the existing limit of 0.000002. See `TestBuilds/r155-build-352-mix/host-final.log`. [Build 359 comparison](tdj1-performance-2.0.md#build-359-host-mix)

## Next on the A10X

### R994 two-deck transition against TDJ1

On 15 December, Erik reported a clean paired mix on the A10X with the original Z1. He ran the same two-deck mix with build 377 and TDJ1 1.6.8.67. Inspector Norse stayed responsive on build 377 when Erik pressed a Hot Cue during playback with a loop active. [Build 377 feedback](../testing/builds/377.json)

CoreDevice confirmed TDJ1 1.6.8.67 on the A10X with iPadOS 17.7.11 on 14 December. The earlier build 368 mix flagged recording field contrast and changing loop edges. Erik verified both visual fixes on build 376. [Build 368 feedback](../testing/builds/368.json) · [Build 376 result](../testing/builds/376.json)

Use the paired transition below to retest a fix that affects live mixing. [Build 377 Mac replay](tdj1-performance-2.0.md#build-377-full-transition-replay)

Use the original Z1 and headphones. Repeat the same transition in TDJ1. Use the same two prepared tracks with valid beat grids in both apps. Match the starting bars, Sync settings and tempo.

1. Keep deck A on the master and cue deck B in the headphones. Start B with Sync on.
2. Drag and release B's waveform, use its preview strip to jump to a chosen bar, then use two fingers to resize a loop. Exit the loop while A plays.
3. Blend B into the master. Check for clean audio on A, immediate touch response and the expected beat and bar on B.

On build 377, keep A playing while B is stopped. Select a loop in an uncached part of B and press Play. Check that B starts in the loop and A stays continuous. Repeat with a second Play during preparation and check that B stays stopped. During the subsequent blend, move Filter while a Delay echo is in the buffer. Listen for the filtered echo on the master and cue. [Cold-loop Play](tdj1-performance-2.0.md#play-after-a-cold-loop-selection) · [Channel Filter after Delay](tdj1-performance-2.0.md#channel-filter-after-delay)

If a fault repeats, record the app, build, track, bar and action. Fix the first repeatable issue that affects the mix, then repeat the transition. If the transition is clean, move to the sustained rehearsal.

### Capture a repeated Hot Cue freeze

Use the result of the ordinary mix before attaching Instruments. If Inspector Norse freezes, note the cue number, loop state and whether the master and headphones keep playing. Leave the app open for capture. During a separate repeat, start Instruments Time Profiler before pressing the recorded cue. Use the app's process and keep the original trace. If capture or export fails, keep the failure output with the build and the observed audio state.

The device crash list contained no stack for the original freeze. The Mac check mapped both Hot Cue handlers to source lines using build 371's matching debug symbols. Build 377 has matching symbols for a trace if the freeze returns. [Build 371 symbols](../testing/builds/371.json) · [Build 377 symbols](../testing/builds/377.json)

### Remaining device coverage

Build 377's sustained mix exposed slow Music loads, frame stutters and missed FX touches. Start the follow-up on build 378. Keep deck A playing while loading a prepared and an uncached Music track on deck B. Check the opening waveform and Play before repeating the five-minute mix. Use the real library, original Z1 and headphones. [A10X acceptance gates](release-gates.md)

1. Start recording a two-deck mix.
2. Browse and load several tracks while the other deck plays.
3. Use Sync, FX, loops and Hot Cues through several transitions.
4. Check the master and headphone cue for dropouts, and watch for stalled waveforms or missed touches.
5. Stop recording and keep the take and tracklist.
6. Share **Settings → About → Share performance report** with the result.

If a problem occurs, note the track, action and elapsed time. Use the report to check audio deadlines, stream continuity, recording drops, memory and thermal state. Compare an observed difference with the same action in TDJ1. Test the controlled Z1 reconnect separately after the uninterrupted run. [Recovery checks](tdj1-performance-2.0.md#two-deck-recovery-with-a-buffered-delay-tail)

## Deferred work

- Defer four-deck work and live stems, including stem slideout follow-up, until the two-deck baseline holds. Keep four decks opt-in. Test four decks and live stems separately when work resumes.
- Keep cached stem preparation on the later roadmap. Measure processing time, memory and audio continuity before promoting it.
- Defer broader controller coverage, Pattern Player, hardware screens, Duo layouts and cosmetic polish. Keep the original Z1 audio and controls in scope.
- Prioritise prompt loading and grid fixes that matter in a mix. Reuse trusted preparation. Leave deeper analysis, new models and richer section labels for idle preparation or later work.
- Keep native key-import verification, external preparation write-back and review of preserved private candidates behind the live-set work.

Erik deferred subscription streaming. Keep the library local-only. A hardware bridge is allowed where required. External format writes and unsupported device protocols require verified mappings.
