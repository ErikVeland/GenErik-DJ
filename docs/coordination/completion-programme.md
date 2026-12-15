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

On 14 December, CoreDevice confirmed TDJ1 `1.6.8.67` on the A10X iPad Pro with iPadOS `17.7.11`. GenErik DJ build 368 replaced build 359 and iPadOS accepted the launch. On 15 December, Erik recorded a test mix with loops and Hot Cues. He reported poor contrast in the recording location field and changing edges on the green loop box. The paired TDJ1 comparison and specific Inspector Norse Hot Cue retest remain open. [Build 368 installation and feedback](../testing/builds/368.json)

Build 376 replaced build 368 on 15 December and iPadOS accepted its launch. It includes the nearby Hot Cue waveform fix from build 375 and addresses the two visual issues from the recorded mix. [Build 376 handover](../testing/builds/376.json)

Use build 377 for the current paired run. Erik verified silent recording discard and the brighter loop boundaries on this build. The complete Mac transition replay passed. [Build record](../testing/builds/377.json) · [Mac replay](tdj1-performance-2.0.md#build-377-full-transition-replay)

Use the original Z1 and headphones. Repeat the same transition in TDJ1. Use the same two prepared tracks with valid beat grids in both apps. Match the starting bars, Sync settings and tempo.

1. Keep deck A on the master and cue deck B in the headphones. Start B with Sync on.
2. Drag and release B's waveform, use its preview strip to jump to a chosen bar, then use two fingers to resize a loop. Exit the loop while A plays.
3. Blend B into the master. Check for clean audio on A, immediate touch response and the expected beat and bar on B.

On build 377, keep A playing while B is stopped. Select a loop in an uncached part of B and press Play. Check that B starts in the loop and A stays continuous. Repeat with a second Play during preparation and check that B stays stopped. During the subsequent blend, move Filter while a Delay echo is in the buffer. Listen for the filtered echo on the master and cue. [Cold-loop Play](tdj1-performance-2.0.md#play-after-a-cold-loop-selection) · [Channel Filter after Delay](tdj1-performance-2.0.md#channel-filter-after-delay)

If a fault repeats, record the app, build, track, bar and action. Fix the first repeatable issue that affects the mix, then repeat the transition. If the transition is clean, move to the sustained rehearsal.

### Capture a repeated Hot Cue freeze

Use the result of the ordinary mix before attaching Instruments. If Inspector Norse freezes, note the cue number, loop state and whether the master and headphones keep playing. Leave the app open for capture. During a separate repeat, start Instruments Time Profiler before pressing the recorded cue. Use the app's process and keep the original trace. If capture or export fails, keep the failure output with the build and the observed audio state.

The device crash list had no GenErik DJ report dated after 5 December. It contains no stack for the reported Inspector Norse freeze. The Mac check matched build 371's signed binary and debug symbols and mapped both Hot Cue handlers to Swift source lines. Build 368's app binary resolves the pad handler. Build 375's signed archive also contains matching debug symbols. A device trace is still needed to locate a recurring freeze. [Build 371 symbols](../testing/builds/371.json) · [Build 375 symbols](../testing/builds/375.json)

### Remaining device coverage

- Resume R50 on the current signed source. Use the original Z1 and real library for a sustained two-deck rehearsal. Include FX, recording, browsing, repeated loads and output recovery.
- Record listening, touch, frame motion and thermal results against that build. Apply the [existing acceptance gates](release-gates.md). The two-deck baseline holds when Erik confirms clean audio and responsive touch through the combined workload.
- After the set, save the report from **Settings → About → Share performance report**. Keep the recording and tracklist with it. The report records audio deadlines, stream continuity, recording drops, memory and thermal state. Use the physical comparison for displayed frames and touch response.
- Compare beat jumps, pane resizing, simultaneous controls and the load swipe in two-deck mode. Use the [TDJ1 fidelity checks](fidelity-1.5.1.md) for wider gesture coverage.

## Deferred work

- Defer four-deck work and live stems, including stem slideout follow-up, until the two-deck baseline holds. Keep four decks opt-in. Test four decks and live stems separately when work resumes.
- Keep cached stem preparation on the later roadmap. Measure processing time, memory and audio continuity before promoting it.
- Defer broader controller coverage, Pattern Player, hardware screens, Duo layouts and cosmetic polish. Keep the original Z1 audio and controls in scope.
- Prioritise prompt loading and grid fixes that matter in a mix. Reuse trusted preparation. Leave deeper analysis, new models and richer section labels for idle preparation or later work.
- Keep native key-import verification, external preparation write-back and review of preserved private candidates behind the live-set work.

Erik deferred subscription streaming. Keep the library local-only. A hardware bridge is allowed where required. External format writes and unsupported device protocols require verified mappings.
