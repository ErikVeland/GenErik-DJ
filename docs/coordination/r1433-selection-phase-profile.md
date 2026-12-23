# R1433 · Locate the remaining work before the first callback

[R1432](r1432-dock-edge-rendering.md) removed eight dock paint invalidations from the sampled resize pass. Its first cue after selection still took longer in two of three partly open comparisons. This check uses the saved current and mask executables to compare the graph update, Time Profiler samples and the measured host layout call.

## Method

Each Mac process walks 448 catalogue steps before loading the private 64-minute R1235 mix. It runs one first load and three repeats beside the four-second peer loop. The browser starts partly open or closed. The headphone cue falls due 4 ms after selection. The 512-frame buffer and 16.67 ms deadline stay in force.

The cue signpost links the selection, native handler and commit clocks to Time Profiler. The test records the first host layout's entry and return on the same main thread. The phase counts omit 0.5 ms at each end. They give priority to a Core Animation commit when a stack also contains a graph update. Inner work such as sizing and text can overlap.

The current executable matches the application and test source on `9e5ae7a1`. The second executable contains the archived R1432 mask trial.

## Standard-frequency captures

The four profiles sample at about 1 ms intervals. The table gives the first load in each process. The times start at selection.

| Browser and renderer | Main thread | To first layout | First layout | Layout return to callback | Selection to callback |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, current | 7821546 | 23.56 ms | 4.72 ms | 5.58 ms | 33.86 ms |
| Partly open, mask | 7824292 | 22.86 ms | 4.59 ms | 3.63 ms | 31.08 ms |
| Closed, current | 7826858 | 22.27 ms | 6.38 ms | 4.62 ms | 33.27 ms |
| Closed, mask | 7829363 | 21.70 ms | 4.18 ms | 2.17 ms | 28.06 ms |

Before the first layout call, 284 of 288 samples across all 16 loads included a SwiftUI graph flush. Sizing or placement appeared in 42 samples and dynamic child updates in 41. Between layout return and the callback, 53 of 54 samples included a Core Animation commit.

For the partly open first load, the mask reduced the interval after layout by 1.95 ms. The graph still occupied about 23 ms before layout began. The unprofiled R1432 comparison remains the timing baseline.

## Finer capture

A separate partly open capture of the current renderer samples at about 100 µs intervals. The first host layout began 27.72 ms after selection. The first callback arrived at 41.56 ms.

Across its four loads, 962 of 982 samples before the first layout included a graph flush. Sizing or placement appeared in 135, observation propagation in 128 and dynamic child updates in 122. `DeckView.content(size:)` appeared in 44 samples and its track getter in 19. The side-panel handle called the track getter in eight of those samples. The trace leaves the deck identity of those calls open.

Core Animation commits appeared in all 241 samples between the first layout return and the callback. Zero stacks in the measured windows matched the full Observation cancellation stack from the [A10X watchdog report](r1267-observation-stack-audit.md).

## Verification and next check

All 20 profiled loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 4,782,592 stereo frames. Streaming reported zero read misses, missing frames and I/O errors. The current closed-browser profile recorded a 26.17 ms software render gap. Use the unprofiled replay for performance comparisons.

Test reusing the track availability read for both side-panel handles within one deck content evaluation. Physical touch, audible playback and the reported A10X freeze remain open.

`TestBuilds/r1433` holds source and executable references, replay settings, export digests and analysis. `archive.txt` locates the raw captures on the T5. It also retains the incomplete capture. The first fine capture replay passed before Instruments ran out of local space during the save. Its raw kernel trace remains on the T5. Both R1346 traces were copied and verified on the T5. Their original workspace paths link to the preserved bundles.
