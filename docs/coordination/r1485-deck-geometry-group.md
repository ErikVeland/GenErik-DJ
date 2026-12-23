# R1485 · Isolate deck geometry grouping during browser dismissal

[R1484](r1484-utility-strip-fit.md) reduced scroll sizing during browser resize. A follow-up analysis separated the mouse event, SwiftUI graph update and Core Animation commit in the interval from selection to first host layout.

The R1484 profile sampled four held-reply loads. SwiftUI graph work outside the mouse event and Core Animation commit accounted for 1,006 of 1,130 running samples. Of those, 1,001 included the same graph update path from the hosting view's run-loop observer. The mouse event accounted for 78 samples. The loading flag update appeared in 56 of those. Most of the sampled work followed the input action.

The trial removes the geometry grouping modifier around both decks and their divider. It keeps the stack, split, clip, controls and browser grouping. The live tablet path already skips the panel animation when a deck is active. The modifier might still add work when SwiftUI builds and applies a new layout.

## Private mix replay

The control is the exact Release executable from `7e730f61`. The trial applies the one-modifier patch to the same source. Both binaries exercise the same tablet layout. Each run walks 448 catalogue steps and opens the same 208-entry Music playlist. It uses the mounted Load slider from the partly open position. The windowed replay loads the private R1235 mix once and repeats the load three times. The peer plays a four-second loop.

The mounted headphone button falls due 4 ms after selection. The replay uses 512-frame blocks and the existing 16.67 ms cue limit. Two pairs hold the Music reply for 100 ms. Two pairs use an immediate reply. Each mode runs once in both orders.

## Workspace checks

Four focused Release tests passed. The iOS SDK parsed the changed source. The separate Mac capture compared the workspace at the closed, expanded, partly open and dismissed browser stops. All eight playing-deck captures matched pixel for pixel in landscape and portrait. The peer deck kept its phase, generation and source frame. Repeated stopped-deck baseline captures differed during animation, so they do not establish a stopped-deck visual comparison.

## Timing

Times are in milliseconds. Resize measures the move from the expanded browser to the partly open position before selection. The other columns start at selection and give the first load and the slowest repeat.

| Run | Worst resize | First host layout starts | First cue signal | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: | ---: |
| Held A, baseline | 35.90 | 26.84 / 29.95 | 44.97 / 50.08 | 41.21 / 49.60 | 124.06 / 116.38 |
| Held A, trial | 40.71 | 29.85 / 33.19 | 49.69 / 56.94 | 47.79 / 53.90 | 130.52 / 117.31 |
| Held B, trial | 42.63 | 31.77 / 31.54 | 56.77 / 49.64 | 48.07 / 49.83 | 121.77 / 113.55 |
| Held B, baseline | 38.74 | 31.86 / 31.58 | 44.67 / 56.46 | 43.48 / 55.33 | 120.47 / 115.77 |
| Immediate A, trial | 38.22 | 27.70 / 30.96 | 41.54 / 51.88 | 42.53 / 56.47 | 85.11 / 72.00 |
| Immediate A, baseline | 39.49 | 29.86 / 29.64 | 45.51 / 58.55 | 44.66 / 54.08 | 83.39 / 65.73 |
| Immediate B, baseline | 32.73 | 16.51 / 28.42 | 31.70 / 52.83 | 29.84 / 48.11 | 65.91 / 61.68 |
| Immediate B, trial | 43.61 | 26.59 / 32.01 | 48.33 / 55.06 | 44.91 / 47.23 | 81.36 / 70.72 |

Without the grouping, the first headphone signal arrived 4.72 to 16.63 ms later in three of four pairs. The first full waveform mounted later in all four pairs. The worst resize before selection grew in three pairs. The first host layout timing changed direction with the run order.

All 32 loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,497,152 stereo frames with zero streaming faults. All 32 early cues exceeded 16.67 ms.

## Decision

Retain the current geometry group. The remaining graph work follows the input action. Isolate the SwiftUI invalidations from the incoming deck's preparation state and the browser close in the next measurement. The reported freeze, cue deadline and physical A10X acceptance remain open.

`TestBuilds/r1485` holds the archived trial patch, binary digests, trace analysis, images and replay logs. The repository check reports the same ten historical archive links as the baseline.
