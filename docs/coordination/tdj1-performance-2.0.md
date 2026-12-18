# TDJ1 performance fidelity for 2.0

Erik approved 40 of 40 matches in the frozen TDJ1 1.6.8.67 rubric in the default workflow. The final source also needs Erik's sustained A10X acceptance with the original Z1. Vendor round trips remain public release gates. [Frozen rubric](../../tools/fidelity/rubric.json) · [A10X gates](release-gates.md) · [Vendor qualification](external-library-sync-2.0.md#acceptance)

## Workflow results

| Workflow | Current evidence | Next check |
| --- | --- | --- |
| Complete two-deck Z1 mix | Erik reported a clean paired mix with build 377 and TDJ1 1.6.8.67 on the same A10X and original Z1. | Run the sustained mix. |
| Performance gestures and waveform | The Inspector Norse Hot Cue freeze did not recur with a loop active on build 377. Build 359 source passed ten Mac overlap and touch handoff checks. Its colour replay matched all nine Inspector Norse starts to bar lines. | Check live touch response and waveform motion during the sustained mix. |
| Sustained set | The build 377 A10X report had clean audio counters. Erik signed off the FX drawers on build 379. The build 381 retest still slowed when both decks played. | Compare one and two scrolling decks on build 382. Repeat the sustained mix once frame pacing and visual Pause feedback pass. |
| Frozen 40-case rubric | Build 375 source has 16 matches, 7 differences and 17 unverified cases. All 37 selected Mac tests and 12 reference probe groups passed. | Recover the original collection for P05. Use the live mix to identify the next performance fix. |

The initial source is `ceb086d9`, signed as build 359. Keep each result tied to its own build. [Build record](../testing/builds/359.json) · [Build 351 mix](completion-programme.md#13-december-2026-baseline) · [Build 375 rubric](fidelity-1.5.1.md#14-december-build-375-source-benchmark)

### Build 377 full transition replay

The Mac replay used build 377 application source, the original Z1 report format and a cold 20-minute track on deck B. Deck A's master matched the uninterrupted control during load, cue and live pad recalls. The synced entry arrived at output frame 96,000 at 48 kHz. The centre blend differed from the expected mix by 0.00000003 peak amplitude.

All three Hot Cues reached distinct positions. A newer cue replaced a pending recall with all 127 standard command slots full. The cold stripe jump landed on bar 8 with continuous cue audio. The recorder saved all 477,568 frames with zero drops. The AIFF matched the earlier build 373 replay byte for byte and both tracks appeared in the text and XML tracklists.

The hash-verified TDJ1 1.6.8.67 reference completed 438 crossfader checks, 96 Z1 Cue sequences and 64 synced Play cases. Logs are in `TestBuilds/r994-build-377-full-mix/`. Erik then reported a clean paired mix on the A10X and original Z1. [A10X mix](completion-programme.md#r994-two-deck-transition-against-tdj1)

The two-minute Mac run read 89.5 MiB through a 64 MiB stream cache. It recorded all 5,760,000 frames without drops, missed source frames or audio and control deadline misses. The first one-minute run stayed within the cache and failed that coverage check. Audio and recording checks passed in both runs.

### Build 382 full transition replay

The offline Mac replay used the application source from signed build 382 and the same generated 20-minute incoming track and Z1 reports as build 377. Deck B reached its synced entry at output frame 96,000. Deck A's master stayed sample-identical to its control while Deck B loaded and recalled three different Hot Cues. A newer cue replaced a pending recall with all 127 standard command slots full. The cold stripe jump landed on bar 8 with continuous cue audio.

After a six-second centre blend, the recorder saved all 477,568 frames with zero drops and listed both tracks. The AIFF matched the build 377 take byte for byte. The probe, recording and receipt are in `TestBuilds/r994-build-382-full-mix/`. The A10X frame pacing, visual Pause response and first Play delay still need physical checks. [Build 382 record](../testing/builds/382.json)

### Build 382 five-minute rehearsal

The Release Mac validator ran both decks through six FX slots at 48 kHz with 512-frame callbacks. It read 221.3 MiB through the 64 MiB stream cache and completed 47 full-source analysis passes and 233 searches of a 115,219-track catalogue. The startup check also started the cold incoming track and kept a cancelled load stopped.

| Check | Result | Existing limit |
| --- | ---: | ---: |
| Audio deadline misses across 28,125 callbacks | 0 | 0 |
| Longest audio callback | 1.77 ms | 10.67 ms |
| Control deadline misses across 15,000 batches | 0 | 0 |
| Longest control completion | 0.65 ms | 20 ms |
| Captured stereo frames saved | 14,400,000 of 14,400,000 | All |

The run had zero timestamp gaps, missing source frames or recording drops. Both decks finished in Play. A separate scan found one leading silent frame and zero silent frames inside the AIFF. The text and XML tracklists each contained two entries. The validator verified its build inputs before and after the run.

The Mac used silenced built-in output. The sustained A10X set with the original Z1 still needs Erik's listening, touch and frame-pacing checks. The source receipt, result and recording are in `TestBuilds/r994-build-382-sustained/`. [Build 382 record](../testing/builds/382.json)

### Build 377 five-minute rehearsal

The Mac Debug validator ran build 377 source with two streamed decks, six FX slots, full-source analysis and library search. It read 221.4 MiB through the 64 MiB stream cache. All 28,126 audio callbacks and 15,000 control batches met their deadlines. The longest callback took 1.48 ms, and the longest control completion took 0.53 ms.

The AIFF saved all 14,400,000 captured frames with zero recorder drops. It had one leading silent frame and zero silent frames inside the take. Both tracklists contained two entries. The Mac used silenced built-in output. Evidence is in `TestBuilds/r994-build-377-sustained/`. [A10X rehearsal](completion-programme.md#remaining-device-coverage)

### Build 377 sustained A10X result

Erik reported that loading tracks was the largest slowdown. He also reported slow frame motion, occasional stutters and missed touches when FX menus and the 2D pad went under other elements.

The report shows 47,865 audio callbacks and zero deadline misses, timestamp gaps, missing source frames or recording drops. The longest callback took 2.43 ms. At 48 kHz and 512 frames, the audio callback budget was 10.67 ms. The recorder accepted 16,581,632 frames, about five minutes and 45 seconds.

The report also shows a peak process footprint of 800 MiB, serious thermal state and a maximum monitor gap of 3.87 seconds. It reports `stereoMaster` and an empty controller list. The report measures audio and monitor activity. Frame rate, touch delivery and the time from track selection to first waveform need direct observation or a trace.

Start with R1072. The baseline Mac test held renderer admission after the Music waveform was ready. The browser stayed open. A second test showed that the deck lost a saved waveform that the preview had already read. The fix reveals the deck when the opening waveform is ready and retains a matching prepared waveform through the handoff. Retest the time to the first usable waveform and then check the FX overlap and frame motion in the same mix. The original report is in `TestBuilds/r1072-native-load-handoff/`. [Build 377 feedback](../testing/builds/377.json)

### Build 378 FX and playback feedback

Erik reported that the FX menu and 2D pad still went under the preview waveform and missed touches. The existing menu reserved six 44-point rows below its 44-point selector. On a 184-point drawer, that leaves 124 points outside the drawer. The new layout shows three complete rows there. The menu scrolls to the remaining effects, and a drag only selects a visible row.

Erik also estimated that playback fell to around 10 fps, including with both FX drawers closed. The 20.41-second A10X trace measured 25–26 display surface swaps per second across the 19 complete seconds between the endpoints. The median interval between named app surfaces was 41.67 ms. The device stayed in serious thermal state throughout the capture.

Swift Observation accounted for 10,749 of 19,774 running main-thread samples by leaf library. Build 378's matching debug symbols also resolved samples in the arrangement overlay and deck time readout. Use this trace to reduce playback-driven observation work before changing waveform geometry. The trace and exported tables are in `TestBuilds/r1073-r1074-fx-and-display/`.

Build 379 adds display callback intervals, the longest gap and the number of gaps of 50 ms or more to the performance report. It excludes idle and inactive intervals. Repeat the FX check and the drawers-closed playback check on the A10X. [Build 379 record](../testing/builds/379.json)

### Build 379 playback and waveform feedback

Erik signed off the FX drawers. Playback felt better overall, with uneven frame motion and stutter. He reported that deck B's waveform briefly disappeared on Play and blipped on Pause. [Build 379 feedback](../testing/builds/379.json)

The A10X delivered 832 display callback intervals over 29.77 seconds, about 28 callbacks per second. Of those intervals, 126 lasted at least 50 ms. The longest was 108 ms, and the device stayed in serious thermal state. The report shows 2,813 audio callbacks with zero audio deadline misses, timestamp gaps, render failures or missing source frames. These counters measure callback delivery. The build 378 trace measures display surface swaps.

The iPad switches between a stationary waveform and a scrolling waveform at Play and Pause. The replacement starts with up to 128 waveform bins while it retrieves the prepared index. Past those bins, a prepared track can draw an empty section during the handoff. Keep the same waveform view and index for the loaded track and start or stop its display clock with transport. The original report is in `TestBuilds/r1075-waveform-transport/`.

### Build 380 waveform acceptance and playback feedback

Erik verified that Deck B's waveform stays visible through Play and Pause while Deck A plays on the A10X. He reported continued stutter and a further drop in frame rate. On Pause, the audio stopped while the display lagged. The build has no measured frame rate or Pause timing. [Build 380 feedback](../testing/builds/380.json)

Build 381 keeps waveform setup stable while the display clock advances the scrolling waveform. Changes to transport, loops and the grid still update waveform setup. The wide-deck Loop button uses the loop state directly. The overview, scrolling overlay and time row share each deck's arrangement cue result until its inputs change. The time row reads the playhead once per update. [Build 381 record](../testing/builds/381.json)

All 11 selected Mac tests passed. A test advanced both decks through 119 playback updates with zero waveform setup invalidations. Pause invalidated the stopped deck's waveform setup while the other deck kept following playback. Measure the effect on frame pacing and visual Pause response on the A10X.

### Build 381 one-deck and two-deck playback

Erik reported full frame rate with one track playing and a slowdown when both tracks played. The frame-rate observation is visual. The app report measures display callback delivery while display clients are active. It does not identify the playing decks in either sample window.

| Sample window | Recorded callback time | Callbacks per active second | Gaps of 50 ms or more |
| --- | ---: | ---: | ---: |
| Start to 30 seconds | 29.81 s | 35.0 | 99 |
| 30 to 60 seconds | 14.01 s | 22.1 | 79 |

The longest recorded callback gap was 141 ms. Thermal state stayed serious at the sampled points. The report includes 5,631 audio callbacks with zero deadline overruns, timestamp gaps, render failures or missing source frames. Keep the original report in `TestBuilds/r1074-dual-deck/`. [Build 381 feedback](../testing/builds/381.json)

#### Build 381 A10X trace

Erik began with Deck A playing, Deck B stopped and both FX drawers closed. Instruments recorded for 55.40 seconds. The cue to start Deck B went out about five seconds into the trace. App surfaces and CPU samples end at about 24 seconds. The trace has no marker for Deck B's actual start.

From second 1 through second 24, the app presented 503 surfaces, about 22 per second. Median spacing was 50 ms. The rate was about 22 per second before and after the cue. The A10X stayed in serious thermal state throughout the trace.

Instruments classified 454 of 504 hitches in the measured window as commit-to-render delays and 50 as pre-commit delays. Swift Observation accounted for 9,417 of 22,406 running main-thread samples by leaf library. Build 381's matching debug symbols resolved application samples in the arrangement overlay's symbol drawing and the ending cue and deck time views.

The recorded frame pacing is poor. The trace does not establish the added cost of a second playing deck. Erik also reported a long Deck A start before Instruments attached. That needs timing from the Play press through audible output. The original trace and exports are in `TestBuilds/r1074-dual-deck/`. [Build 381 feedback](../testing/builds/381.json)

#### Build 381 stopped-deck trace

The 16 December rerun started before the cues to play Deck A and then Deck B. The requested sequence gave Deck A five audible seconds before the second start. Instruments recorded for 50.68 seconds. App CPU samples ended at 20 seconds, and the touch tables and sampled app stacks gave no Play timestamp.

In the captured portion, the app presented 22 surfaces with a median gap of 825 ms. Instruments classified 21 hitches as pre-commit delays and three as expensive commits. Swift Observation was the leaf library in 17,831 of 19,432 running main-thread samples. The A10X stayed in serious thermal state.

The trace establishes severe UI stalls during the captured interval. The Deck A press-to-audio time and the effect of starting Deck B still need confirmed transition markers. Evidence is in `TestBuilds/r1074-dual-deck/first-play/`. [Build 381 record](../testing/builds/381.json)

#### Reduce work in the scrolling arrangement overlay

Reuse the waveform tile for the aligned section rail. Each frame moves the same rail with the waveform until the tile changes. The rail Canvas is two points high in the scrolling deck. The hint Canvas receives the cue data and draws prepared symbols at the current positions.

The build 382 report records display callback timing separately for one scrolling waveform and for multiple scrolling waveforms. It excludes callback intervals across those transitions from the separate counts. Compare both conditions on the same A10X with the same tracks and both FX drawers closed. Check that the bars, colours and markers stay aligned through Play, Pause and loop wraps. [Build 382 record](../testing/builds/382.json)

#### Build 382 A10X Time Profiler

Build 382 was installed and opened on 16 December. Erik confirmed both tracks were loaded and stopped before the capture. He heard Deck A within one second of the first Play press and reported less smooth scrolling with both decks playing. The Play cues for A and B went out about eight and 14 seconds into the trace. The trace has no timestamp for either Play press or for the actual start of Deck B.

Time Profiler recorded for 75.44 seconds. App CPU samples span 0.26 to 75.44 seconds. RenderBox, AttributeGraph and SwiftUI together accounted for 5,720 of 12,903 running main-thread samples by leaf library. The matching build 382 symbols place deck time readout, playback monitor and arrangement views in the sampled stacks. Audio render samples were present before the first Play cue, so the trace cannot identify the first audible frame from that thread's appearance.

The app report contains six intervals with one scrolling waveform and zero with multiple waveforms. Five of the six intervals were at least 50 ms and the longest was 698 ms. This is too little data to quantify the slowdown. The report logged 11,284 audio callbacks with zero deadline overruns, timestamp gaps, render failures or missing output frames. It identifies the stereo master route with no listed controller. Evidence is in `TestBuilds/r1074-dual-deck/build-382-time-profiler/`. [Build 382 record](../testing/builds/382.json)

#### Build 383 A10X one-deck and two-deck comparison

Erik started with both tracks loaded and stopped, both large waveforms visible and both FX drawers closed. He confirmed that scrolling looked less smooth with both decks playing. The report now identifies each playback phase from the audio engine and counts callbacks with valid waveform positions for all playing decks.

| Playback phase | Measured time | Callbacks per second | Gaps of at least 50 ms per second |
| --- | ---: | ---: | ---: |
| Deck A, first sample window | 29.88 s | 51.8 | 0.07 |
| Deck A, immediately before B | 14.99 s | 27.1 | 3.67 |
| Both decks, first interval | 14.34 s | 22.8 | 5.23 |
| Deck A, after the first two-deck interval | 5.48 s | 26.1 | 4.20 |
| Both decks, second interval | 5.75 s | 22.4 | 5.56 |

The large drop started with A alone. Starting B then cut callback delivery by another 16% and increased long gaps by 43% against the preceding A-only interval. Both waveforms supplied positions in 325 of 327 intervals in the first two-deck phase. The synchronous display callback work peaked below 0.16 ms in the main comparison phases. The 8,443 audio callbacks had zero deadline overruns, timestamp gaps, render failures or missing output frames. All four thermal readings were serious. The route was stereo master with no listed controller. The table measures callback delivery. Presented frame rate requires a separate measurement.

Time Profiler captured 110.35 seconds, with app CPU samples from 0.47 to 110.34 seconds. In matched 12.37-second windows immediately before and after B started, main-thread samples rose from 5,744 to 7,440. SwiftUI, AttributeGraph and Swift Observation rose from a combined 140 to 185 leaf samples per second. RenderBox fell from 79 to 73. During the 292 ms two-deck gap, sampled app stacks included the deck time readout, performance dock, playback monitor and arrangement views.

The trace points to main-thread view updates as a contributor to the added two-deck stutter. The next scoped change is to update the time row and deck controls only when their displayed values change, then repeat the phased test. The cause of the earlier A-only drop and the contribution of each view remain open. The first trace also needs a longer uninterrupted two-deck window for sustained acceptance. Evidence is in `TestBuilds/r1077-waveform-timing/build-383/`. [Build 383 record](../testing/builds/383.json)

#### Build 385 retained waveform artwork

The iPad display link now moves the waveform tile through Core Animation. The tile includes the loop outline and section rail. It changes artwork when the playhead crosses a tile boundary or the drawing inputs change. Arrangement labels and marker inputs update when their displayed values change. A model refresh publishes both viewport positions together.

The focused host check delivered 1,201 positions over ten seconds at 120 ticks per second. The waveform needed nine tiles, including the initial tile. A seek reached its exact frame on the same tick. All 20 fixed and adaptive beat cases and 11 section-edge cases matched direct viewport geometry. A normal two-deck mix on the A10X remains the frame-pacing and touch check. [Build 385 record](../testing/builds/385.json)

The native two-deck Hot Cue replay kept the other deck's waveform on its own clock. The arrangement check kept both observers quiet while the countdown text and marker position stayed the same. It also confirmed that a new countdown label and a moved marker update independently.

The first 90-second host recording had zero audio overruns or drops and one late control timer wake. The timer fired 70.45 ms late and its control work took 0.09 ms. The isolated repeat met all deadlines and saved all 4,320,256 captured frames, with no silent frames inside the take and two tracks in each tracklist. Both runs and the recording receipt are in `TestBuilds/r1079-retained-live-waveforms/`. Build 385 was then installed on the A10X.

#### Build 385 single-deck stall

Erik reported an approximately 200 ms freeze every 1.5 beats with one track playing. On Deck A the report measured 1,064 callback intervals over 12.90 seconds. Twenty intervals lasted at least 50 ms and the longest lasted 344 ms. The largest measured display callback workload was 10.19 ms. The report logged zero audio deadline overruns, timestamp gaps and missing output frames. The report has no tile-boundary timestamps. [Build 385 record](../testing/builds/385.json)

The retained tile controller replaced its hosted SwiftUI view and forced layout on each tile change. Build 386 restores the earlier SwiftUI waveform path and keeps the stable arrangement data, batched viewport publication and deck readout changes. The host timing, Pause/resume and live Hot Cue checks passed. The next A10X check is the same single track at the same zoom. Device evidence is in `TestBuilds/r1079-retained-live-waveforms/build-385/`. [Build 386 record](../testing/builds/386.json)

#### Build 386 shorter single-deck stall

Erik reported a shorter stutter every beat. Build 386 recorded 35 gaps of at least 50 ms in 7.66 seconds with A alone. The longest gap was 116 ms, down from 344 ms in the earlier run. The longest measured callback workload was 0.14 ms. The 8,440 audio callbacks had zero deadline overruns, timestamp gaps, render failures or missing output frames. This report does not show which drawing work coincided with each gap. Device evidence is in `TestBuilds/r1081-waveform-raster/build-386/`. [Build 386 record](../testing/builds/386.json)

#### Build 387 prepares waveform artwork ahead of playback

The iPad prepares the three waveform bands on a serial background worker. The cache holds the current tile and the next tile in each direction. Regular scrolling can use the prepared images. A cold seek or a zoom change can still use the vector waveform until its image is ready. Beat lines, loop outlines and cue markers use the same source positions.

The host check verified lookup in both directions, stale-result rejection, the exact section colour edge and transparent headroom. Ten 3,192 × 360 band tiles took 46.11 ms on average and 62.64 ms at most on the host worker. The A10X callback timing and visible stutter remain open. [Build 387 record](../testing/builds/387.json)

#### Build 387 two-bar stutter

Erik reported a brief stutter every two bars and clarified that the earlier intervals were in beats. The longer Deck A phase delivered 2,138 callback intervals in 17.96 seconds, or 119.0 callbacks per second. The longest gap was 17.46 ms. The report logged zero audio deadline overruns, timestamp gaps or missing output frames. The later Animation Hitches capture has app surfaces only through its first 1.38 seconds and does not cover the reported playback interval. The callback report confirms delivery timing. It leaves the brief visible stutter unexplained. Evidence is in `TestBuilds/r1081-waveform-raster/build-387/` and `TestBuilds/r1082-waveform-presentation/`. [Build 387 record](../testing/builds/387.json)

#### Build 388 keeps waveform strips visible across the window change

Build 387 switched the whole visible image when its tile changed. Build 388 keeps five smaller images around the playhead. Four images stay mounted when the window advances by one strip. The worker prepares another image at the edge. Adjacent images share the same horizontal source sample spacing. Host checks verified position continuity, forward and reverse lookups, section colour alignment and transparent headroom. The signed app installed and launched on the A10X. [Build 388 record](../testing/builds/388.json)

#### Build 388 four-bar stutter

Erik reported a brief stutter every four bars. The Deck A phase recorded 2,156 callback intervals in 20.07 seconds. Three intervals lasted at least 50 ms. The longest lasted 744 ms and ended about one second after the engine entered its playing state. The longest measured callback workload was 0.19 ms. The report timestamps only the longest gap and cannot match the other two to bars or artwork changes. Across 8,440 audio callbacks, the engine logged zero deadline overruns, timestamp gaps or render failures. The device reported serious thermal pressure. Evidence is in `TestBuilds/r1083-waveform-pacing/build-388/`. [Build 388 record](../testing/builds/388.json)

#### Build 388 Deck B transition

Erik then reported smooth scrolling with A alone, large stutters while lining up and starting B, and microstutters with both decks playing. The steady A phase delivered 4,101 callbacks in 34.58 seconds. Its longest gap was 22 ms. The display later had a 338 ms gap with A playing shortly before B started and a 330 ms gap shortly after B started. The steady two-deck phase delivered 2,646 callbacks in 22.68 seconds, with no gaps of at least 50 ms and a longest gap of 31 ms. The audio engine logged zero overruns, timestamp gaps or render failures in 33,768 callbacks. The Instruments run overlapped the earlier A-only phase. Its exported GenErik DJ surface rows end about 10 seconds after the trace began, before this playback started. The cause of the large display gaps remains open.

When a cold move crosses the prepared window, build 388 draws the temporary waveform at device-pixel resolution in the synchronous Canvas. Build 389 limits that temporary drawing to 512 columns per tile, down from 3,193 at a representative iPad width. It uses the same frame coordinates for the beat grid, section boundaries and loop edges. The worker prepares the detailed strips at full resolution.

The Mac replay drew both waveforms 120 times, including 50 cold moves on B before starting it. Contour preparation for both decks fell from 2.75 ms to 1.26 ms at the 95th percentile. Both runs matched across all 122,880 output samples and all playhead positions. This measures sampling and path construction on the Mac. The A10X transition and sustained scrolling still need verification. [Build 389 record](../testing/builds/389.json)

#### Build 389 synced start and two-deck microstutter

Erik reported better cueing and starting on Deck B. He still saw a stutter when the decks first lined up and microstutters once both were playing. The longest two-deck phase recorded 3,039 callback intervals in 26.01 seconds, or 116.9 per second. Its longest gap was 29.1 ms, and 3,032 intervals had valid positions for both waveforms. A separate, shorter two-deck phase had a 129.3 ms gap about 526 ms after the phase began. Several brief paired phases recorded no complete two-waveform intervals. The report measures display callback delivery and has no timestamp for the Sync press or presentation of the image. The device reported serious thermal pressure. The audio engine logged zero deadline overruns, timestamp gaps, render failures or missing output frames in 14,068 callbacks. Evidence is in `TestBuilds/r1084-dual-deck-presentation/build-389/`. [Build 389 record](../testing/builds/389.json)

#### Build 390 retains the waveform layers and follows queued starts

Build 390 subscribes a queued waveform to the display clock before the transport starts. It shows the parked markers until the engine returns a playing position. Five Core Animation layers hold the images. When the window moves by one strip, four image slots retain their contents. The host check verified that the layer crop removes only the border samples. The transport replay verified the exact scheduled Beat Lock start and that the waveform followed on the first display tick, before the control monitor refreshed. Installation and launch passed. Physical frame pacing and the first synced start remain open. [Build 390 record](../testing/builds/390.json)

#### Build 390 pre-alignment stall and fast drags

Erik reported a large stall before the decks first aligned and a difference in the feel of fast waveform drags. A 357 ms display callback gap ended 6.5 ms before the app recorded both decks playing. A 399 ms gap ended 419 ms into that phase. In all 239 measured paired intervals, both waveforms supplied a position. The audio engine recorded 8,444 callbacks, with zero deadline overruns, timestamp gaps, render failures or missing output frames. The report records callback timing and identifies when the gaps occurred. It cannot identify the work that delayed them. Evidence is in `TestBuilds/r1085-waveform-throw/build-390/`. [Build 390 record](../testing/builds/390.json)

The TDJ1 1.6.8.67 ARMv7 touch replay varied the time between moves from 10 to 150 ms. In all 48 sequences, the `0x92` and `0x93` release messages carried the last tracked displacement from `0x8f`, even when the lift coordinate was 30 points farther. Fast and slow packet sequences matched by direction and distance. The archive's scratch release path at `0x34618` adds that displacement to the latched source position. The replay uses the archived ARMv7 slice in `TestBuilds/r994-t05-current/reference-armv7`. This checks the touch packets and the source handoff. Physical feel and frame pacing need the paired iPad test.

Build 391 keeps the touch-down anchor through a rapid reversal and uses the touch timestamp for scratch speed. Lifting an active playing drag releases the last tracked position. A stopped drag places the playhead at the lift position. Ordinary moves submit audio and update the viewport directly. The existing playback monitor publishes transport state, which avoids a second full refresh on every move. The host replay matched 6,144 output samples from Deck A against the uninterrupted control in each drag direction. Build 391 installed and launched on the A10X. The pre-alignment stall and the physical feel remain open. [Build 391 record](../testing/builds/391.json)

Erik tested build 391 and raised stutter and frame drops. The A10X had both GenErik DJ build 391 and TDJ1 1.6.8.67. A read-only USB inventory found 45 reports in GenErik DJ's shared reports folder. The newest was from build 390. No timing is available for the build 391 run. Erik asked to use his hands-on feedback in place of a filmed repeat. The archive replay supplies the release reference. A physical finding for the difference in throws between the two apps is still open. [Build 391 feedback](../testing/builds/391.json)

#### Latch the waveform on the first move

Erik put individual frame drops aside and prioritised the feel of waveform throws. The ordinary TDJ1 1.6.8.67 controller reads the live source at the first drag message (`0x8b`, call at `0x2b5b6`). Later moves and lift add signed displacement to that same source position. The archived replay verified this in 48 sequences with deliberately different touch-down and first-move positions, both directions, quick reversals, 10 and 150 ms move intervals, and all combinations of Sync and Flux flags. The fixture captures the audio requests at the transport boundary. The replay is in `TestBuilds/r1086-touch-anchor/`.

GenErik uses the current playing position when it accepts the first drag move. It measures movement from the original finger position and uses the last tracked move on lift. Focused host checks cover motion before the first move, a rapid reversal, the final release and precise stopped placement. The physical feel remains open.

#### Scratch audio during a waveform throw

R1091 replays the TDJ1 1.6.8.67 ARMv7 UI packets through the ordinary drag controller and scratch renderer. The controller reads the source once, on the first move. All 16 cases send the last tracked position on lift, across both deck states, both directions, two speeds and two lift offsets. Lifts without a movement packet send no scratch request.

The eight render cases use the variable-rate path in `0x1948dc` and `0x188068`. A movement changes the rate of the active scratch voice. Its cursor moves forward or backwards across callbacks as the rate builds. The movement also requests PCM at the indicated position. The playing cases prepare a replacement voice at lift. The stopped cases leave ordinary playback stopped. Evidence is in `TestBuilds/r1091-final-throws/`.

GenErik now keeps one continuous scratch voice during the throw and smooths signed speed changes. The large waveform follows the finger and keeps the playhead centred during the drag. Both deck states use the first-move source and the last tracked position. GenErik retains its exact manual drop, with waveform snapping when enabled on a playing deck. The scratch response uses the archive's timing as a reference. Physical feel and sample-level equivalence remain open.

All eight focused Mac tests passed. The four rendered throw cases kept scratch audio audible and the other deck's master sample-identical. They covered both directions and both deck states. The full Z1 transition and its three Hot Cue recalls passed. The 477,568-frame recording had zero dropped frames and matched build 394 byte for byte.

#### Show the saved Music waveform during audio opening

Erik reported that loading from Music was the largest slowdown in the build 377 mix. Build 378 returned to the deck after the opening waveform was ready. The browser still covered a saved waveform while the audio source opened.

The app now returns to the deck when it retrieves a complete saved waveform for a previously opened, on-device Music track. The waveform is a preview while audio opens. A Play press can queue during this wait and playback starts after the usual audio checks. Reopening the browser during the wait keeps it open. The practical load time on the A10X remains open.

The host check held the audio source until the preview appeared. It passed for completed and cancelled loads. Separate checks passed for first-use Play and sample-identical output from Deck A during a Deck B selection. Logs are in `TestBuilds/r1087-music-waveform-preview/`.

#### Get the incoming Music deck ready for Cue and Play

Build 392 waited for the two-second PCM reserve before it sent a Music load to the renderer. This wait occurred after the decoder had already provided audio for the opening waveform and fingerprint. The host replay counted 11 blocks before submission for a first-time and a repeat load while Deck A played.

When the other deck plays, a local Music load at the start of the file can now use the whole PCM blocks already decoded for the opening. The renderer still checks coverage for the current rate and callback size. The read-ahead worker fills the longer reserve after admission. A10X timing remains open.

Both 44.1 kHz host cases submitted after two blocks, down from 11. Deck B played in the headphones with the crossfader closed. Deck A's master matched the uninterrupted control sample for sample, and Deck B reported zero missing output frames in the checked audio. Seven focused cases passed. Logs are in `TestBuilds/r1088-music-cue-ready/`.

#### Time the Music load to Z1 headphone cue

Build 393 recorded Deck B entering playback. It had no timestamps for track selection, the Play press or the headphone cue signal. R1089 uses one monotonic clock for all three markers. The report gives selection-to-Play, Play-to-output and total elapsed time in milliseconds.

The last marker is the first Deck B cue signal at or above −80 dBFS that the app renders for channels 3 and 4 of the original Z1. The detector uses the cue, cue-mix and monitor gains. It measures app render time. The Z1 hardware, headphones and the listener add time outside that measurement.

The host check held the Music source open and verified that queued Play kept the original press timestamp. It then routed independent signals from Deck A and Deck B through the native four-channel renderer. Deck A alone and an unmarked output left the timing blank. Deck B's cue signal set the timestamp once. The app writes the result with the next performance report update. Logs are in `TestBuilds/r1089-z1-cue-timing/`.

### Build 359 host mix

The 48 kHz replay used a 20-minute uncached track. Deck A matched the uninterrupted control through the fader sweep, load, cue and Sync. Deck B started at output frame 96,000. The centre mix differed from the expected sum by 0.00000003 peak amplitude, below the existing 0.000002 limit. Endpoint routing and cue isolation passed. The build 352 centre-mix failure did not reproduce.

The scoped Mac replays also passed all seven cold-load and recording cases and 12 Z1 interruption cases. The recording check needed access to macOS Core Audio outside the sandbox. The package test command stopped during compilation after these replays passed. Retain both attempts in `TestBuilds/r994-build-359-performance/`.

### Build 359 touch and waveform handoff

The hash-verified TDJ1 executable delivered only the contacts that UIKit ended or cancelled in all 12 cases. The archive also passed 24 EQ releases, 12 crossfader contact sequences and 12 Freeze pinch and handoff cases.

Ten build 359 source checks passed using the existing test fixtures and the Mac renderer. They cover a moved loop with the crossfader held, a stripe pinch with either finger lifted, and EQ while the loop moves and the Z1 sends input. The checks cover resident and streamed playback for the waveform and stripe. The peer cue stayed sample-identical in the overlap checks. The stripe jumped on its scheduled beat after the surviving finger panned the viewport.

W04 still needs the paired physical gesture check. W05 still needs measured frame presentation and touch timing under load. The archived replay verified 60, 30 and 20 Hz timer settings across its platform classes. Those settings do not measure the pace of displayed frames on the iPad. Logs are in `TestBuilds/r994-build-359-performance/`. [Cancellation reference](fidelity-1.5.1.md#uikit-cancellation-of-waveform-contacts) · [Display reference](../../Analysis/Traktor-DJ-1x/README.md#binary-evidence-for-the-display-update-loop)

### Live Hot Cue after the two-deck transition

The Mac replay used build 362 source, original Z1 reports and a 20-minute test track. After the cold load, headphone cue, synced entry and centre blend, it closed the fader to deck A and used the same pad press and release handlers as the on-screen buttons on deck B. B had an active loop before each press. All three pads produced distinct audio. The inside pad kept the loop. Both outside pads, including a cold cue 11 minutes into the file, exited the loop and reached their saved positions.

The master matched the uninterrupted deck A control sample for sample through the pad recalls. In the test signal, the checked headphone callbacks had continuous output while B changed position or waited for the destination. A second press also replaced a pending cold recall. The following 12 callbacks stayed on the later cue's loop. The Mac handler returned within 0.30 ms in the three individual recalls. This measures the host model entry points. Erik's later build 377 retest did not reproduce the freeze on the A10X.

All 48 live seek cases ran against the hash-verified original executable. With an active loop, TDJ1 starts a cue outside the bounds at Loop In. GenErik uses the saved position and leaves the old loop under R1048. Keep this difference open under T05. The original source behaviour explains the repeated Loop In destination. The cause of the reported freeze remains unconfirmed. The replay and its output are in `TestBuilds/r994-live-hotcue-mix/`. [Archive behaviour](fidelity-1.5.1.md#playing-hotcue-inside-an-active-loop) · [Build 355 report](../testing/builds/355.json) · [Build 362](../testing/builds/362.json)

### Live Hot Cue under renderer pressure

Build 363 source repeated the two-deck cold load, headphone cue, synced entry and centre blend on the Mac. Deck B then started an uncached Hot Cue while playing a loop. The replay filled all 127 standard renderer slots before pressing a second pad inside that loop.

The second pad reached its saved position and kept the loop. The following 12 callbacks kept deck A sample-identical to the uninterrupted master and kept B audible in the headphones. The earlier cold cue did not take over. All 45 focused Swift cases also passed. The replay used synthetic audio and original Z1 input reports. The Inspector Norse freeze still needs its A10X retest. Logs and the probe are in `TestBuilds/r994-hotcue-pressure-363/`. [A10X run](#first-a10x-pass)

#### Build 368 live control pressure

The build 368 Mac replay completed the two-deck transition with a 20-minute cold track. All three live pads reached their saved positions. With an active loop and all 127 standard renderer slots full, the second pad took over from a pending cold recall. Deck A's master stayed sample-identical to its control. Deck B stayed audible in the headphones and stayed on the latest pad through the following 12 callbacks.

The paired input test sent the same 28 reports in serial and as one read in both Z1 framings. TDJ1 retained all 28 fader positions and six button edges in the legacy read. In the length-prefixed read it retained one fader position and zero edges. GenErik preserved the report sequence in both framings, published once for the whole read and matched its serial master and headphone PCM. Three focused Swift tests passed across seven cases, including the surviving EQ finger with the queue full. A03 records the confirmed input difference. Physical Z1 delivery and touch timing under this load remain open. [Archived reader](../../tools/fidelity/arm_z1_input_batch.py) · [Build 368](../testing/builds/368.json)

### Build 370 overlapping releases

The paired Freeze replay covered 48 conditions across two stereo excerpts, both waveform and pad lift orders, two drag durations, rates of 0.8× and 1.25×, and 64-, 128- and 256-frame callbacks. Build 370 produced the same audio from resident and streamed sources in all 48 pairs.

Both engines returned on the same scheduled frame to the same source position. They stayed audible for all 1,024 captured frames in each of the 24 pad-first releases. The maximum relative stereo RMS difference was 0.3301% during the lift fade and 0.000022% after it. The comparison starts with the pad audio already playing.

Fifteen focused Mac cases also passed. Releasing Loop Stutter or the turntablism controls kept the other deck's PCM and clock exact. Effect pads retained their own contacts, and a released Delay kept its buffered tail. M05 still needs the paired Slicer and FX release during the physical mix. The capture hashes and results are in `TestBuilds/r994-build-370-freeze-release/`. [Paired replay](../../tools/fidelity/compare_freeze_pad_app.py) · [Build 370](../testing/builds/370.json)

### Build 373 recorded transition

One Mac replay recorded the whole transition from deck A through a cold 20-minute load, headphone cue, synced Play and centre blend on deck B. Delay stayed on deck A. Three Hot Cues reached distinct positions on deck B. With all 127 standard command slots full, a second press replaced a pending cold recall. A later stripe jump left the loop and reached the selected position by the end of the first 128-frame callback after its scheduled bar. The headphone signal stayed audible during the checked cue recalls and stripe jump. Deck A's master matched its uninterrupted control where it was isolated.

After a six-second centre blend, the recorder saved all 477,568 frames at 48 kHz with zero drops. The saved 24-bit AIFF differed from rendered master samples by at most half of one quantisation step. Both tracks appeared in the text and XML tracklists. The replay used generated audio, original Z1 input reports and the offline Mac renderer. The physical comparison and sustained acceptance stay open. The probe, take and checksums are in `TestBuilds/r994-recorded-transition-373/`. [Build record](../testing/builds/373.json) · [A10X run](#first-a10x-pass)

### Waveform position after a nearby Hot Cue

The Mac clock replay fed two playing decks at 48 kHz through 256- and 512-frame audio callbacks and 60 and 120 simulated display ticks per second. Steady scrolling advanced on every tick. After a forward Hot Cue 30 ms ahead of the current source position, 11 of the 16 timing combinations still showed the old relative waveform position a second later. The renderer had advanced by 24.2 ms after cue pre-roll. The display treated that advance as routine movement and carried the error forward at playback speed. That offset is about ten points on a 1,064-point waveform showing five beats at 120 BPM.

The transport now reports when a live pad commits a jump. On the next display tick, that deck uses the new source position directly. All 16 nearby cues matched the reported position on their first displayed tick and had no additional lag after one second. The other deck scrolled without a hold in all 16 far-cue controls. The complete Z1 transition saved all 477,568 audio frames with zero drops. Its AIFF was byte-for-byte identical to the build 373 replay.

All 16 focused tests passed on the Mac after a branch switch interrupted the first compile. The replay tests the clock input to the waveform. Measured frame presentation on the A10X remains open. Evidence is in `TestBuilds/r994-waveform-cadence-374/`. [Signed build](../testing/builds/375.json)

### Recording field and scrolling loop from the build 368 mix

Erik recorded a mix with loops and Hot Cues on the A10X on 15 December. He reported light grey text on the white field beside Save and a green loop box that grew and shrank on the large waveform. [Build 368 feedback](../testing/builds/368.json)

The recording location field now uses the same dark background and light text as the library search field. The green loop box now shares the waveform tile's scroll transform. It draws the outline inside the real source bounds, including when the loop is narrower than one point. The renderer still supplies the active loop bounds.

The baseline geometry test measured one point for a loop that covered 0.375 points. The new replay also compared Loop In and Loop Out across tile changes and a wrap. Erik confirmed both visual fixes on the A10X with build 376. Logs are in `TestBuilds/r1068-r1069-a10x-recorded-mix/`. [Build record](../testing/builds/376.json)

### Play after a cold loop selection

Keep deck A on the master while deck B is stopped. Select a loop in a part of B that has not been read yet, then press Play. On build 362 source, Play cancelled the loop's stream preparation and started B at the old position. The replay selected a loop at 2–3 seconds. The renderer left the loop off and played from the file start. A stayed on its original clock.

Play now keeps the start pending until the selected loop command succeeds. It then uses the ordinary Play planner with that loop. A second press cancels the start and lets the loop finish preparing. The renderer retains the existing loop bounds and Play timing rules. The A10X mix and live cue checks remain open.

The fixed Mac replay started B at exactly 88,200 source frames with the loop armed. A reached the same source frame in both runs. With Sync on, the second replay queued B on the ordinary reference clock and landed on its scheduled output frame with the same loop. The seven focused transport tests passed in a serial run. The parallel run exceeded the shared streaming capacity before some cases reached their inputs. Logs are in `TestBuilds/r1053-cold-loop-play/`.

Build 363 also passed the full cold-load mix and live Hot Cue replay. Eight combined control cases filled all 127 standard renderer slots during EQ cancellation, a waveform loop move and original Z1 input. Both streaming and resident cases retained the surviving EQ finger and applied the final loop bounds. Peer headphone PCM matched the control through release. A03 still needs the same combined burst against the original engine. Build 363 is signed and ready for the next handover. [Build record](../testing/builds/363.json)

### Channel Filter after Delay

TDJ1 applies trim, the three performance FX slots, EQ and Filter in that order. Channel fader and headphone cue routing follow this chain. The archive replay checks the command queue and stereo buffer at two trim settings, two block sizes and three combinations of occupied slots. It uses distinct transforms to verify the render order. [Archive replay](../../tools/fidelity/arm_deck_fx_chain.py)

Build 365 applies EQ and Filter before Delay. Sweeping Filter after a sound enters the Delay buffer leaves the first echo unchanged. The change puts EQ and Filter after the FX rack while keeping trim before it. Stems without an FX send rejoin the deck before EQ and Filter. This also applies when a deck pauses and its effects are still audible.

In the host replay, a full low-pass move reduced the body of a 6 kHz echo by 76.33 dB in the master and cue. The build 365 renderer reduced it by 0 dB. The result was the same after pausing the effect deck. The 20-minute cold-source Z1 transition replay also passed with a maximum blend error of 0.00000003 peak amplitude. Logs are in `TestBuilds/r994-deck-fx-chain/`.

#### Buffered echo comparison on build 368

The paired replay used the archived TDJ1 Delay and Filter processors in the verified deck order and the build 368 transport. Each rendered 250 Hz, 1 kHz and 6 kHz bursts at 44.1 kHz and 120 BPM. The probe moved Filter to full low-pass after the input ended and before the first echo. It ran with Delay held and after releasing Delay.

Each of the first two unfiltered echoes began on the same output frame in both engines. GenErik master levels agreed with the TDJ1 deck signal within 0.001 dB. The first filtered echo's attenuation agreed within 0.002 dB across the GenErik master, headphone cue and TDJ1 deck signal. The archive's second filtered 6 kHz echo measured 27.77 dB higher in total RMS. DC offset accounted for 98.3% of that archive window's power. The 6 kHz component stayed below −129 dBFS in both engines.

The local probes, samples and source hashes are in `TestBuilds/r994-paired-delay-filter-368/`. During the paired A10X mix, engage Delay on a bright hit and move Filter to full low-pass before the first echo. Listen on the master and cue while the other deck plays. Repeat after pausing the effect deck. M04 remains open for the combined DSP and device comparison. [Build 368](../testing/builds/368.json) · [Archived processing order](../../tools/fidelity/arm_deck_fx_chain.py)

## First A10X pass

1. Use two prepared tracks with the same audio, starting bars, Sync and tempo in both apps.
2. Play A on the master. Browse and load B. Cue B in the Z1 headphones, press Play with Sync on and blend through the centre.
3. Repeat the load with a long uncached track on B while A plays. Check master continuity and waveform movement. Note when the Z1 Cue press first takes effect.
4. While both decks play, check live Hot Cue, waveform drag, stripe jump, pinch and loop release. Note the first action that changes the mix or stalls.
5. Compare Inspector Norse's first internal colour change with its bar line. Check the main snare and quieter hits at the normal mix zoom and one closer zoom.

For a failed step, record the build, track, bar, gesture, audio or display result and repeatability. Retain a trace or recording when available. Apply one fix, then repeat the whole affected workflow. [Original mix procedure](completion-programme.md#first-test-on-the-a10x)

## Reference and work order

Use the retained TDJ1 traces for the first observed difference. The display traces cover tile reuse, input dispatch, presentation and overlay positions. They do not measure A10X latency. Use the original collection for P05. Keep cases open when matching evidence is missing. [Waveform traces](../../Analysis/Traktor-DJ-1x/README.md#binary-evidence-for-scrolling-waveform-tiles) · [Frozen runner](../../tools/fidelity/run.sh)

On 14 December the local executable matched the frozen SHA-256. Its ARM replay passed 438 crossfader target checks and 48 headphone cue sweeps. TDJ1 gives both decks full crossfader gain at the centre. Its cue send uses 0.85 gain independently of the channel volume and crossfader. The replay logs are in `TestBuilds/r994-build-359-performance/`. [Crossfader response](fidelity-1.5.1.md#crossfader-response) · [Headphone cue](fidelity-1.5.1.md#deck-headphone-cue-switch)

The original 5,999-entry `collection.nml.gz` remains unavailable at the recorded TDJ1 iCloud location. The R843 receipt remains evidence for that run. A generated 5,999-entry XML and gzip both passed on build 362 source. P05 needs the original file.

The next physical check is the Music load handoff on build 378. Keep deck A playing while loading a prepared and an uncached track on deck B. Repeat the sustained mix and use the recording and performance report to locate interruptions, missed controls or waveform problems. [A10X handover](completion-programme.md#remaining-device-coverage)

Spend up to 60 minutes on the first investigation of a difference. End it with a paired reproduction or the specific evidence gap. Extend only for a reproducible performance blocker with a named next test. Complete the mix and sustained pass before widening the rate and format matrix. For B04, match TDJ1 by retaining saved loop bounds and leaving the loop off after relaunch. This supersedes R579's active-loop restore requirement for default 2.0.

### First Play after relaunch

Build 359 turns a saved active loop back on at launch. Its first Play can wrap at the old Loop Out. The TDJ1 replay retained the loop bounds and cleared the active flag for all 48 restored sessions. The 96 ordinary first-Play cases went past Loop Out. The 96 armed-loop controls wrapped.

The 2.0 recall path now loads the saved bounds with the loop off. It prepares normal playback on the loaded deck. Build 363 resumes the saved source position. The archived TDJ1 scheduler starts within five source frames of the file start in all 48 fresh loads with a supplied decoded voice. B04 therefore has a confirmed difference in the replay. R579 still governs the saved position. Confirm the cold relaunch on the iPad before changing that behaviour. [Media-ready comparison](fidelity-1.5.1.md#r994-first-play-after-media-attachment)

Build 360 passed the resident and streamed relaunch replays. Both retained the loop bounds after saving again. The first Play continued past Loop Out. Legacy state decoding and both missing-track controls passed. The native armed-load control still wrapped. The affected Mac targets compiled on retry after a branch switch interrupted the first compile. Logs are in `TestBuilds/r994-inactive-loop-recall/`. [Build record](../testing/builds/360.json)

### First Music track after launch

The iPad can show the cached Music catalogue during workspace restoration. A track selected in that window used to wait for the workspace before opening its audio. The app now opens and decodes the first waveform preview while the saved workspace loads. It waits for the restored library before it registers the track and acts on queued Play.

The new Mac regression failed on the previous source because the workspace was already ready when Music received the audio request. On the candidate, Music received the request first. Queued Play then used the same track ID and saved cue, with no export. Logs are in `TestBuilds/r1055-cold-music-opening/`.

The longer waveform test stopped the deck and then waited for full preparation while the set was still protected. The corrected test uses **End Performance** and verifies the saved cue and grid after the waveform completes. On build 365's app source, 17 focused tests passed across 18 cases. These include continuous peer audio during a cold load, idle colour-cache repair, section preparation and bar alignment. The protected set still permits idle repair of saved waveform colour caches and preparation of song sections. Logs are in `TestBuilds/r1055-first-waveform-test/`.

The original binary has separate catalogue restore and track loader paths. Compare launch, first visible library rows, first usable waveform and first audible Play on the same A10X catalogue. B05 still needs those paired timings. [TDJ1 startup evidence](../../Analysis/Traktor-DJ-1x/README.md#binary-evidence-for-startup-and-recall)

### Choose a deck from the iPad library

The archived iPad loader claims only contacts within 20 points of the handle centre. Build 360 loaded deck A or B from the two stationary touches outside that range. The iPad now applies the handle rule to release as well as drag. The phone and VoiceOver load actions retain their existing entry points. This updates the iPad edge-tap behaviour in R582.

Build 361 source matched 126 of 126 directional load decisions and both outside-handle taps. All 24 focused host cases passed, including four iPad checks at compact and tall sizes. B02 is a host match for these vectors. Verify physical touch and queued-deck protection during the A10X mix. Logs are in `TestBuilds/r994-loader-contacts/`. [Archive loader replay](../../tools/fidelity/arm_loader.py) · [Build record](../testing/builds/361.json)

#### Protect a queued or playing deck from replacement

The native TDJ1 loader replay ran 18 releases across both destinations and stopped, queued and playing states. All six committed drags sent the load event to the parent listener. All six short drags returned without a load event. The six releases from another contact left the held contact in place. The fixture supplies touch geometry and a recording listener for the native event dispatcher. The rendered warning and the real listener's reaction still need the device comparison.

In a separate replay, the archived worker accepted all 16 resolved different-track replacements and reused all 16 same-track selections. It preserved the other deck's state in every case. On build 368 source, five Mac tests passed. The warning was active for the armed, protected deck. The queued replacement attempt retained the track, cue and scheduled beat. A second Play cancelled the queued start and allowed the next load while the other deck kept playing. The playing deck guard refused a replacement too.

For B03 on the A10X, compare the warning during a committed drag towards a queued or playing deck. Check whether releasing the contact can replace the track and interrupt the mix. The paired B03 check remains open. Logs and input hashes are in `TestBuilds/r994-load-protection-368/`. [Native worker replay](../../tools/fidelity/arm_resolved_library_selection.py) · [Build 368](../testing/builds/368.json)

#### Build 382 Music load protection

The Mac replay attempted to load a different Music track while Deck A played and Deck B waited for a synced start. Both decks refused the load before the app opened the replacement source. Deck A kept its track and playhead. Deck B kept its track, playhead and scheduled beat. A second Play cancelled Deck B's start. The next load opened the replacement once and left Deck A audible.

All 16 focused host tests passed. They also checked that the opening waveform appears before the full Music file prepares and that opening a track on Deck B preserves Deck A's audio. The 18 archived TDJ1 contact cases and 32 resolved selection cases matched the earlier replay. The contact replay uses an injected listener. The resolved worker stops the old voice when it receives a different track. The original warning and the real listener's decision still require the A10X check. B03 remains open. Evidence is in `TestBuilds/r994-build-382-load-protection/`. [Build 382 record](../testing/builds/382.json)

### Recommendation tempo while mixing

The iPad recommendations used the shared master BPM when the reference deck was playing with Sync on. The pane still displayed that track's source BPM. The header now updates with the list and shows its ranking tempo. With a stopped or unsynced reference, it shows the source BPM.

Twelve focused Mac tests passed. A 120 BPM source displayed the 136 BPM ranking target while synced to the playing master. All six catalogue scenarios kept the same candidate IDs, order and compatibility flags. R638 still governs track order. The recommendation comparison against TDJ1 and the A10X browser check remain open. [Ranking evidence](fidelity-1.5.1.md#r994-recommendation-score-terms-and-row-grades)

#### Ready the recommendation seed without scanning the catalogue

Before ranking could start, the browser searched the Music catalogue on the main thread for the reference deck's linked item. The scan also ran for an imported file with no Music links. In paired Release Mac runs with 115,219 generated entries, the 95th percentile fell from 7.8 ms to 0.0023 ms for a track linked to the last entry and from 8.5 ms to 0.0020 ms for an unlinked file. Each run measured 60 lookups per deck. Peak memory for the complete measurement process rose from 128.7 MiB to 136.8 MiB.

The catalogue now builds the source lookup when it loads. When a track has several Music links, the browser still uses the earliest matching item in the catalogue. The lookup also retains the first item when a source appears more than once. Six focused tests passed and all six recommendation catalogue results matched build 373. The local logs are in `TestBuilds/r994-live-recommendation-seed/`. Browser responsiveness and memory use during a mix on the A10X remain open.

### Landmark actions after a grid edit

Build 366 showed a suggested landmark on the edited grid during performance. The Sections editor still used its old saved frame. Promoting the landmark to a Hot Cue saved that frame. In the Mac replay the grid moved by 250 ms. The section colour and the suggested chorus marker moved to 4.25 seconds, but promotion saved the cue at 4.00 seconds. It also accepted a suggested mix region that contained no full bar.

The editor now uses the same projected landmarks as the waveform. Accept locks the displayed position and promotion saves it to the cue. A suggested mix region needs a full bar to become a loop. Existing Hot Cues and locked or accepted landmarks keep their saved positions. The original analysis stays available to reproject after later grid edits.

All 30 focused Mac checks passed. The chorus cue landed at 4.25 seconds, the mix loop used the complete bar within its suggested region, and the manually placed vocal cue kept its original frame. The first combined run found one test expecting the old Bridge colour. The corrected check compares the generated cue with the current section colour. Logs are in `TestBuilds/r1057-landmark-grid/`.

All six waveform layout cases passed across both decks in normal, Effects and Freeze layouts. The full-image text scan missed a visible Freeze label. The corrected check reads the header and verified it in all 24 saved images.

On build 367, move the grid phase on a prepared track, open Sections and promote a suggested landmark. Compare its position with the displayed bar, then recall the new cue during the mix. [Build record](../testing/builds/367.json)

#### Suggested first downbeat after a grid edit

The build 368 Mac regression moved the grid by 250 ms. The section started on the new bar. The suggested first downbeat still appeared at the old frame and a promoted Hot Cue used that old position. The suggested downbeat now uses the same bar alignment as the other suggestions. Accepted and locked landmarks retain their positions.

All 16 focused Mac cases passed. They cover the edited fixed grid, adaptive downbeats, Hot Cue promotion and both decks' section colours in normal, FX and Freeze views. The original failure and passing logs are in `TestBuilds/r1060-suggested-downbeats/`.

#### Automatic Hot Cues from saved sections

On build 369 source, a saved arrangement started at 0 and 4.125 seconds. The waveform showed its section colours at 0.25 and 4.25 seconds on the saved grid. On first load, both automatic Hot Cues used the raw saved section times.

New automatic Hot Cues now use the section positions and colours projected onto the saved fixed or adaptive grid when one is available. Eight focused Mac cases passed. They cover the initial empty bank, a bank with a manual cue, a later saved cue edit and idle section preparation. The fixture also checks distinct colours for neighbouring sections with the same role. The failure and passing results are in `TestBuilds/r1061-cached-section-cues/`.

#### Hot Cue colours after section preparation

On build 370 source, the first load gave the new Hot Cue the colour of the displayed section at 4.25 seconds. The next preparation pass switched it to the preceding section's colour. When the raw boundary was later than the displayed bar, it also gave the cue the preceding section's name. The cue kept its saved position at 4.25 seconds.

Cue refresh now uses the same bar-aligned sections as first preparation. All 16 focused Mac cases passed, including raw boundaries on both sides of the displayed bar, cue edits and deletions, adaptive downbeats, and saved sections after both decks stop. Three audio fixture imports failed in the sandbox and passed on the same executable with Core Audio access. Logs are in `TestBuilds/r1062-section-cue-colour-refresh/`. Check the cue colours and names after preparing a track on the A10X and reloading it.

### Waveform signal before drawing

The hash-verified TDJ1 reducer emits four signed 16-bit values per record. At the finest level, both apps use 64 samples per bin. Both put the 60 Hz, 1 kHz and 6 kHz tones in their expected dominant lanes. The original reducer uses six levels. The current GenErik band waveform uses four.

| Check | TDJ1 reducer | GenErik band waveform |
| --- | --- | --- |
| Samples per level | 64, 128, 256, 512, 1,024, 2,048 | 64, 256, 1,024, 4,096 |
| Coarser tone records | Each of the first three lanes differed from a simple peak merge. The fourth lane matched all 186 peak merges. | Each coarser lane took the maximum of four finer bins. |
| High-band peak for seven isolated impulses | One or two bins after the input bin. | In the input bin for all seven. |

These comparisons use synthetic mono input in the archive and the same samples on both GenErik channels. The position results precede viewport mapping. W03 still differs. The detail plot replay below traces level selection and alignment. The original decoder input scale remains open. The A10X W05 frame pacing check remains open. Logs are in `TestBuilds/r994-waveform-signal/`. [Archived reducer replay](../../tools/fidelity/arm_waveform_reducer.py)


### Waveform detail during zoom

The archived detail plot doubles the raster pixel interval when it samples the cached waveform. It moves through the six levels at 64, 128, 256, 512 and 1,024 source frames per raster pixel. It interpolates between records at each level. The GenErik plot interpolates below 64 frames per pixel and takes the maximum of overlapping bins at wider settings.

The paired replay uses 168 isolated attacks at 44.1 kHz across 14 zoom scales and four viewport origins. It measures the high-band crest at the geometry each renderer produces for a 256-pixel tile. A positive offset places the crest after the source impulse.

| Source frames per raster pixel | TDJ1 crest offset | GenErik crest offset |
| --- | ---: | ---: |
| 8 | +7.59 to +16.18 px | −3.50 to +4.00 px |
| 48 | +1.33 to +3.43 px | −0.81 to +0.50 px |
| 128 | −0.76 to +0.10 px | −0.24 to +0.50 px |

The archive's reducer timing difference reaches the geometry and changes with zoom. A single waveform offset would move attacks too far at some zoom levels. The music replay below checks timing and contrast in decoded stereo passages. The paired A10X run supplies physical presentation and touch timing evidence for W05.

The archive replay supplies the reduced blocks directly to the geometry routine and captures the vertices before OpenGL. The host fixture uses the production GenErik band and column types. Logs are in `TestBuilds/r994-waveform-signal/`. [Archive replay](../../tools/fidelity/arm_waveform_viewport.py) · [GenErik replay](../../tools/fidelity/check_waveform_viewport.swift)

### Kick and snare readability

The same source timeline fed both renderers for two three-second stereo music excerpts and a four-second labelled drum groove. The archive used a controlled stereo average with continuous reducer state. GenErik used its normal stereo path. A second GenErik pass used the same stereo average as the archive. All 316 archive tiles matched on replay. The tone and impulse outputs also matched their earlier records exactly.

At 48 source frames per raster pixel, median crest differences across bands ranged from 1.6 to 4.4 ms in the two music excerpts. The labelled groove's ghost snares were 18–21% of the next main snare in both apps across the tested zooms. The stronger repeatable difference was the height of the attack relative to the sound immediately before it.

| At 48 source frames per raster pixel | TDJ1 crest to preceding level | GenErik stereo | GenErik mono control |
| --- | ---: | ---: | ---: |
| Labelled kicks, 7 events | 3.78× | 16.07× | 16.07× |
| Labelled main snares, 4 events | 14.63× | 6.57× | 6.57× |
| Dune excerpt treble attacks, 9 events | 1.69× | 2.67× | 2.79× |
| I Like It excerpt treble attacks, 8 events | 6.37× | 19.52× | 23.08× |

The comparison uses the peak in the first 14 ms around each attack and the median level from 19 to 5 ms before it. Audio band rises identify 49 candidate events in the excerpts. The groove uses saved event times. The mono control preserves the contrast difference, so stereo combining alone does not explain it.

For the live comparison, check whether a main snare gets lost against adjacent kick or bass during a transition. If that occurs, use the recorded passage to match the relative layer contrast while preserving the weaker hits. The reference decoder path and the A10X presentation and touch results remain open. The replays and measurements are in `TestBuilds/r994-waveform-music/`. [Archive music replay](../../tools/fidelity/arm_waveform_music.py) · [GenErik music replay](../../tools/fidelity/check_waveform_music.swift)

### Reuse the native opening audio

The native load decodes up to half a second for the first waveform and audio fingerprint. The old playback path decoded these frames again. In the Mac AVAssetReader replay, the decoder moved back from frame 22,050 to 8,192 when it served the first playback block.

The same decoder now retains and serves its validated preview samples. A request that crosses the preview boundary copies the cached portion and decodes the remainder. The buffer uses at most 256 KiB per native opening. The whole-track waveform still waits for idle periods under the existing performance guard.

The WAV and AAC replays matched independent decoder samples through the prefix boundary and a later seek. The first two of the tested 8,192-frame reads kept the decoder at frame 22,050. The third continued from that frame.

Three focused Mac test bodies passed when run directly against the built core. The package command stopped during its broader controller test compilation. In the native load replay, deck A matched the uninterrupted control over 64 callbacks. Three callbacks ran while the 20-minute track on deck B was still loading. Full waveform work remained deferred while deck A played.

Build 362 is signed and ready for the next handover. Use a long, uncached Music track on deck B. Check the time to the first usable waveform and Play while deck A keeps playing. The replay and test output are in `TestBuilds/r1052-native-opening/`. [Opening regression](../../Replica/Tests/TDJCoreTests/FirstLoadStreamingTests.swift) · [Build record](../testing/builds/362.json)

### Headphone cue during a native cold load

The build 362 Mac replay used original Z1 reports, a playing deck A and a 20-minute Music track on B. Cue and Mode plus Cue reached the app while the provider held B's load. Deck A's master matched an uninterrupted control. After admission, B played in the headphones with only its half-second waveform preview. The master received B when the crossfader opened. The centre mix matched its expected sum, and Cue Off left both decks playing.

TDJ1 changes the headphone cue only after its deck lookup finds the target. The archive passed 96 Cue sequences with both decks registered and 96 controls with only the peer registered. In 12 fresh archived loads, TDJ1 registered the new deck before it called media attachment. The 24 reuse cases kept an existing deck. GenErik accepts the earlier Cue press in the held-provider test.

The physical comparison needs to identify which Cue presses can reach each app during a cold load. Record the first change in Cue state and the first audible signal with the fader closed. The Mac replay measures routing and continuity. It uses an unresolved grid to check immediate Play. The prepared-track Sync test and A10X frame pacing check retain their own scope. Logs are in `TestBuilds/r994-native-cue-mix/`. [Archived Cue dispatch](../../tools/fidelity/arm_z1_headphone_cue.py) · [Archived deck registration](../../tools/fidelity/arm_session_media_loader.py)

### Two-deck recording under load

The Release Mac validator used the app source in signed build 362. It ran both decks at 48 kHz with 512-frame callbacks, six FX slots, recording, analysis and a synthetic library with 115,219 tracks. It checked cold startup and cancellation before playback. The validator silenced the hardware output.

| Mac rehearsal | Audio callbacks | Control batches | Longest callback | Longest control completion | Frames saved |
| --- | ---: | ---: | ---: | ---: | ---: |
| 60 seconds, with loop recalls | 5,625 | 3,000 | 3.69 ms | 0.251 ms | 2,880,000 |
| 120 seconds, sequential read-ahead | 11,250 | 6,000 | 2.73 ms | 0.257 ms | 5,760,000 |

Both runs met all deadlines. The limits were 10.67 ms per audio callback and 20 ms per control completion. Both saved every captured frame, with zero missing stream frames, timestamp gaps or recording drops. The loop run completed 58 cue recalls, 209 analysis passes and 44 searches. The sequential run completed 447 analysis passes and 97 searches. Both decks were playing at the end of each run.

The first 60-second sequential run read 47,710,208 bytes against a 67,108,864-byte pool. The validator failed its read-ahead coverage gate. It met the audio and control deadlines and saved every captured frame. The 120-second repeat read 93,847,552 bytes from the 286-second fixture and passed the same gate.

The hardware comparison still needs the real library, original Z1, physical touch and displayed frames. Compare the recording and tracklist on the A10X after the sustained rehearsal. The Mac run and its source receipt are in `TestBuilds/r994-sustained-362/`. [A10X release gates](release-gates.md) · [Build 362](../testing/builds/362.json)

### Build 363 five-minute rehearsal

The Release Mac validator ran on the source of build 363. Both decks streamed the 691-second fixture at 48 kHz with six FX slots and 512-frame callbacks. Forty-five full-source analysis passes and 221 searches of a 115,219-track catalogue completed during the test.

| Check | Measured | Limit or expected result |
| --- | ---: | ---: |
| Audio callbacks | 28,126 | 0 deadline misses |
| Longest audio callback | 3.24 ms | 10.67 ms |
| Control batches | 15,000 | 0 deadline misses |
| Longest control completion | 7.93 ms | 20 ms |
| Stream read | 232,128,512 bytes | 0 missing frames |
| Recorded frames | 14,400,512 | All captured frames saved |

The recording had no drops or timestamp gaps. A separate scan of the 24-bit AIFF found no fully silent stereo frames between the start and end of the audio. Both decks remained playing at the end. The source receipt, validator result and PCM scan are in `TestBuilds/r994-sustained-363/`. The A10X sustained set and matched TDJ1 recording still need a physical run. A04 remains open. [Build 363](../testing/builds/363.json) · [A10X rehearsal](completion-programme.md#remaining-device-coverage)

### Build 366 five-minute rehearsal

The Release Mac validator repeated the build 363 workload on the signed build 366 source `1b0d4c25`. Both decks streamed the 691-second fixture at 48 kHz with 512-frame callbacks. The six FX slots exercised 11 effect types while the app recorded, ran 53 full-source analysis passes and completed 278 searches of the 115,219-track catalogue.

| Check | Build 363 source | Build 366 source | Limit |
| --- | ---: | ---: | ---: |
| Audio callback deadline misses | 0 | 0 | 0 |
| Longest audio callback | 3.24 ms | 3.02 ms | 10.67 ms |
| Control deadline misses across 15,000 batches | 0 | 0 | 0 |
| Longest control completion | 7.93 ms | 0.38 ms | 20 ms |
| Captured frames saved | 14,400,512 of 14,400,512 | 14,400,000 of 14,400,000 | All |

Build 366 had zero missing source frames, timestamp gaps and dropped recording frames. Both decks finished in Play. A separate scan found zero fully silent stereo frames inside the recording. The validator receipt confirmed unchanged build inputs through the run. Logs, the receipt and the PCM scan are in `TestBuilds/r994-sustained-366/`.

This was a silenced Mac run with the built-in output route. A04 remains open for the paired A10X rehearsal with the original Z1. [Build 366](../testing/builds/366.json) · [A10X rehearsal](completion-programme.md#remaining-device-coverage)

### Build 368 five-minute rehearsal

The Release Mac validator repeated the build 366 workload on signed build 368 source `08cedeb1`. Both decks streamed the 691-second fixture through six FX slots at 48 kHz with 512-frame callbacks. The app completed 53 full-source analysis passes and 282 searches of the 115,219-track synthetic catalogue. The startup check also confirmed that a cold incoming track started output and that a cancelled load stayed stopped.

| Check | Measured | Limit or expected result |
| --- | ---: | ---: |
| Audio callbacks | 28,126 | Zero deadline misses |
| Longest audio callback | 2.25 ms | 10.67 ms |
| Control batches | 15,000 | Zero deadline misses |
| Longest control completion | 0.22 ms | 20 ms |
| Captured frames saved | 14,400,000 of 14,400,000 | All |

The callback timestamps had zero gaps and the stream had zero missing output frames. Both decks finished in Play. The final AIFF had one leading silent frame, as on build 366, and zero silent stereo frames within the take. Both the text and XML tracklists contained two entries. The source receipt and PCM scan are in `TestBuilds/r994-sustained-368/`. The Mac output was silenced. A04 still needs the paired A10X rehearsal. [Build 368](../testing/builds/368.json) · [A10X rehearsal](completion-programme.md#remaining-device-coverage)

### Build 375 five-minute rehearsal

The Release Mac validator repeated the same 691-second stereo source on both decks at 48 kHz with 512-frame callbacks. It used six FX slots and exercised 11 effects. During the recording it completed 15,000 control batches, 52 full-source analysis passes and 281 searches of a 115,219-track catalogue. The source receipt matches signed build 375 source `8c036aa2`.

| Check | Build 375 source | Test limit |
| --- | ---: | ---: |
| Audio deadline misses across 28,125 callbacks | 0 | 0 |
| Longest audio callback | 4.68 ms | 10.67 ms |
| Control deadline misses across 15,000 batches | 0 | 0 |
| Longest control completion | 1.85 ms | 20 ms |
| Captured frames saved | 14,400,000 of 14,400,000 | All |

Both decks finished in Play. The source stream recorded zero missing frames and the callback timestamps had zero gaps. A separate read of the 24-bit AIFF found no silent stereo frames inside the take. The XML and text tracklists each held two deck entries. The Mac used silenced built-in output. A04 remains open for listening and touch with the original Z1 on the A10X. Evidence is in `TestBuilds/r994-sustained-375/`. [Build 375](../testing/builds/375.json) · [A10X rehearsal](completion-programme.md#remaining-device-coverage)

### Two-deck recovery with a buffered Delay tail

The build 366 Mac replay interrupted the four-channel output while two file-backed decks played and a take was recording. Deck A had a filtered Delay tail on the master. Deck B stayed isolated in the headphone cue. The closed output wrote zero frames. After the same Z1 port returned with resume permission, the first 512 frames of all four output channels and the finished AIFF matched the uninterrupted control sample for sample. The test covered 44.1 and 48 kHz with the speaker compressor enabled and bypassed. The stream reported zero continuity failures.

All 34 focused Mac cases passed. The 64 archived interruption decisions also passed. They confirm that TDJ1 restarts an active, stopped output after session activation succeeds. GenErik still observes iPadOS resume permission and requires Play after a changed output. The logs are in `TestBuilds/r994-build-366-output-recovery/`. A05 and S01 still need the physical interruption and reconnect on the A10X. [Build record](../testing/builds/366.json) · [Archive decision](../../tools/fidelity/arm_output_interruption.py)

#### Build 382 output and recording recovery

The build 382 source passed 37 simulated interruption and recording cases across six Mac tests. In the streamed runs with an active Delay tail, the first 512 resumed frames on all four output channels and the finished recording matched the uninterrupted control. The route tests also kept output stopped when the Z1 changed until the next Play. The archive reproduced all 64 TDJ1 interruption decisions.

Two disposable recorder processes exited after writing 8,192 stereo frames at 44.1 and 48 kHz. Each take began with 1,024 silent frames, followed by audio that peaked about 104 dB below full scale. The recording browser recovered every frame. Each recovered AIFF matched the normally closed take at the same rate byte for byte. Repeated recovery left one playable copy per take and preserved both originals.

The Mac run used simulated output notifications. A05, S01 and S04 still need physical interruption, reconnect and recording recovery on the A10X. The tests, recovered files and checksums are in `TestBuilds/r994-build-382-recovery/`. [Build 382 record](../testing/builds/382.json)

### Recover a recording after an app stop

A disposable Mac recorder process exited before it closed an AIFF. The file contained 8,192 complete stereo frames, while its header reported zero. Build 367 hid the file in Recordings. The recovery check opened the result as a playable 48 kHz AIFF and compared all 49,152 PCM bytes with the interrupted file. Every byte matched.

When Recordings finds a retained take, **Recover interrupted recordings** copies complete frames into a file marked **Recovered**. It preserves the original and skips takes that already have a recovered copy. The copy runs outside playback and stops if a performance starts. Recovery uses audio already written to disk. A recording interrupted before finalisation can lack a tracklist.

Seven focused Mac recovery cases passed. They cover exact recovery at 44.1 and 48 kHz, an incomplete final sample, cancellation before publication, and access after **End Performance**. The interrupted file stayed hidden from the completed list until recovery published the separate copy. Twelve more cases passed for loading saved recordings, rollover and Z1 recovery.

#### Paired writer exit on build 368

Both writers received the same 8,192 stereo frames at 44.1 kHz. The archived TDJ1 WaveFile writer retained all 32,768 signed 16-bit PCM bytes after the fixture exited. They matched the WAV from a normal close. The interrupted header declared zero audio bytes. The archived close path rewrote the header, and Core Audio reported 8,192 frames. The replay uses native archive code for the writer and delegates file I/O to the Mac.

The current GenErik recorder produced an interrupted 24-bit AIFF with a zero-frame header too. Its recovery action created a playable 8,192-frame copy with all 49,152 PCM bytes intact. The archived writer and GenErik results are in `TestBuilds/r994-paired-recording-exit-368/`. The first GenErik forced-exit run is in `TestBuilds/r1058-interrupted-recording/`. [Build record](../testing/builds/368.json)

For the A10X S04 check, quit each app during a disposable take and reopen its recording browser. Check which take it finds and whether it plays. In GenErik use **Recover interrupted recordings** after **End Performance** if required. S04 remains open for the TDJ1 relaunch and the physical recovery result.

## Build 403 sustained A10X checks

R1099 and R1101–R1106, 19 December 2026, Brisbane. Build 403 came from clean source `67b9e4423`. iPadOS accepted the install and launch. The measurements below came from the separate signed diagnostic on iPad7,3. It used the shared interface, callback and recorder. It silenced hardware output.

The `ui3600` runs kept the panels fixed. Both runs exercised two looping decks, cue recalls, effects, recording, background analysis and repeated searches of 115,219 synthetic tracks. Both reached serious thermal state. Both failed the existing control deadlines.

| Measurement | Before overlay change, 1e673c401 | After overlay change, 67b9e4423 |
| --- | ---: | ---: |
| Audio callbacks | 337,601 | 337,562 |
| Audio overruns, timestamp gaps, render failures | 0 | 0 |
| Missing output frames and dropped recording frames | 0 | 0 |
| Late control batches | 100,515 of 118,754 | 104,182 of 143,223 |
| Late share | 84.6% | 72.7% |
| Paired display gaps of at least 50 ms | 15,769 | 3,629 |
| Longest paired gap | 17.54 s | 13.23 s |
| First ten minutes, callbacks per second | 42 | 43 |
| Last ten minutes, callbacks per second | 19 | 36 |
| Peak sampled memory, decimal GB | 1.41 | 1.35 |
| Completed background analyses and searches | 432 and 534 | 379 and 466 |

The longest gap ended about 288 seconds into the repeat. Capture the main thread during the first five minutes and again near the end. Separate the effect of background work from interface updates. The runs completed different numbers of background jobs. These measurements do not establish the cause of the stalls or measure presented frames.

### Earlier checks and limits

- The first diagnostic could not load Whisper. The next run stopped when the shared interface accessed Music. R1101 and R1102 fixed both launch problems. The temporary test ID was `org.generikdj.replica.r1099check`.
- The 60-second run without the DJ interface met all 3,000 control deadlines. The fixed interface missed 996 of 2,685 on `832868702`. One startup on that source failed source preparation. The retry passed. Preserve the startup failure for investigation.
- Five minutes of moving panels produced 462 gaps of at least 50 ms on `3e97d47b1`, 519 on `832868702` and 547 on `1a4510193`. The longest gaps were 1.342, 0.894 and 2.277 seconds. Reverted the resize experiment in `9504acd8a`.
- The device service timed out or crashed during several transfers. The reports were retrieved on retry. Local evidence is in `TestBuilds/r1099/`. The `hour` and `repeat` folders contain the device reports and source fingerprints. The `motion` folder includes the failed startup. The `resize` folder retains the rejected result.
- Thirteen focused host checks passed for waveform positions, cue flags, loop edges and two-deck audio. The report test used a simulated clock. The 720-sample buffer retains about six hours at 30-second intervals. Forced samples shorten that window.
- Physical touch, waveform readability, library switches, the 64-minute load, Loop In, paired starts and an uninterrupted eight-hour A10X set remain open. No listening test or direct TDJ1 comparison ran overnight.

### Eight-hour Mac transport result

R1099 failed the zero-miss requirement. The run lasted 28,800 seconds from 00:55 to 08:55 Brisbane time on 19 December. The verified `render-395` harness used synthetic audio. Its transport source hashes matched `f13152fe4`. The transport sources did not change through build 403.

Two of 2,700,000 render blocks missed the 10.667 ms deadline. The first miss was block 1,834,269. Wall time reached 12.348 ms. The 99th percentile was 1.001 ms. Maximum render CPU time was 3.742 ms. The counters do not identify the cause of the delay.

The harness issued 361,926 commands and loaded 161 generations. Both decks played for 822,048 blocks. No control deadline was missed. All 1,382,400,000 captured frames drained with no recording drops. This run did not exercise the iPad display, physical touch or hardware output. Local evidence is in `TestBuilds/r1099/host.log`, `transport-check` and `harness-check`.

## Build 404 library memory

R1107 stores prepared tracks outside the row. Lookups use indices into the source tracks and the complete row list. Repeated playlist rows share immutable track data.

The Mac debug test `unifiedProjectionKeepsLargeCatalogueRowsBoundedAfterSearch` loaded 115,000 unprepared Music items. It kept the full results while filtering to one song. Each version ran once with the same Swift test filter and `/usr/bin/time -l`.

| Source | Maximum resident bytes | Test duration |
| --- | ---: | ---: |
| Build 403 source, 67b9e4423 | 3,012,427,776 | 9.034 s |
| Build 404 source, cda063c7f | 319,848,448 | 6.676 s |

Local logs are in `TestBuilds/r1107/`. The other 26 checks covered library behaviour, a blocked long mix, waveform motion and two-deck audio. Signing and runtime paths passed.

The sustained diagnostic uses a different search path. These results do not resolve its display gaps. Compare device memory and callback gaps while switching between decks and a large library. Check prepared tracks, duplicate playlist rows and cue response while the other deck plays.

## Build 405 library search

R1108, source `d8e53c115`. The iPad browser reuses the complete library rows for ungrouped search and sort changes. A change to the library, catalogue, playlist version, preparation hints or category forces a rebuild. Playlist groups and ranked suggestions keep their own selection rules.

The Mac debug test searched 115,000 synthetic Music items for `Song 114999`. A rebuild took 5.534 seconds. A second search with row reuse took 3.956 seconds. Both returned the same song. This single comparison ran in that order. It does not measure iPad latency.

Twelve focused host checks passed. Local logs are in `TestBuilds/r1108/`. Check rapid query changes, clearing a search, sorting and catalogue updates while both decks play. Check waveform motion and cue response. The sustained diagnostic uses a different search path.

## Build 406 audio timing

R1109, source `32b5f95a3`. The eight-hour Mac run missed two deadlines. The first miss occurred at block 1,834,269. The second occurred between blocks 1,968,751 and 1,974,375. The cause remains unknown.

Two experimental changes reduced repeated work in the fader code. Both produced identical master and cue samples in a 64-second offline replay. Median CPU time improved by less than 1% in each comparison. I removed both changes. The first replay used invalid timestamps. Local logs and the corrected replay are in `TestBuilds/r1109/`.

Build 406 saves up to 64 callback faults once per performance report. It includes the count of omitted faults and a clock reference. Nine focused host tests passed. They cover report buffer wrap, invalid timestamps and a gap too large to encode. Signing and framework checks passed.

Build 403 remains on the iPad. Compare callback times with display stalls on the A10X. Check audible output, cue response, touch and waveform readability during a full eight-hour set. The silent tests cannot establish live acceptance.
