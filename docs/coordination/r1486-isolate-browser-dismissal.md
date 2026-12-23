# R1486 · Separate browser dismissal from the incoming load

[R1485](r1485-deck-geometry-group.md) found that most sampled work before the first host layout ran after the load input returned. This replay separates the browser close from track preparation and the first headphone cue.

Both modes use one Release executable based on `2ebe44e0`. Each run walks 448 catalogue steps and opens the same 208-entry Music playlist. The mounted slider loads the private R1235 mix from the 346-point browser. The peer deck plays a four-second loop. The replay measures one first load and three repeats.

The normal mode closes the browser on selection. The diagnostic mode holds the same browser presentation open through the cue, transport commit and writes. It then applies the original dismissal and checks that the browser closes and clears its load target. This separates the measured load from the closure, its resize and related updates. It keeps the opening browser size the same in both runs.

Both modes use the mounted headphone button and schedule the cue 4 ms after selection. The button moves with the lower deck. A separate offscreen fixture checked the click in both positions. The replay uses 512-frame software audio blocks and the existing 16.67 ms cue limit. Two pairs use a 100 ms Music reply hold. Two pairs use an immediate reply. Each mode runs once first and once second in both reply conditions.

## Timing

The table gives the first load and the slowest repeat in milliseconds. The layout and waveform times start at selection. Handler wait starts at the cue worker's wake. Cue signal timing starts at the scheduled cue time. The display gap covers selection to transport commit.

| Run | First host layout starts | Handler wait | Cue signal | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: | ---: |
| Held A, normal | 23.22 / 25.82 | 27.59 / 36.30 | 37.93 / 46.81 | 38.29 / 43.64 | 121.35 / 115.41 |
| Held A, deferred | 16.87 / 13.51 | 18.55 / 16.38 | 25.79 / 30.11 | 26.53 / 23.70 | 134.86 / 116.85 |
| Held B, deferred | 15.47 / 13.12 | 15.91 / 15.19 | 24.55 / 27.00 | 26.31 / 21.93 | 129.36 / 124.73 |
| Held B, normal | 22.08 / 32.36 | 27.39 / 41.55 | 42.41 / 55.40 | 34.61 / 46.12 | 120.58 / 121.74 |
| Immediate A, deferred | 20.11 / 15.72 | 21.23 / 20.37 | 29.21 / 31.56 | 30.76 / 27.26 | 70.57 / 43.99 |
| Immediate A, normal | 32.25 / 30.25 | 39.86 / 39.50 | 48.10 / 44.86 | 44.67 / 44.70 | 90.63 / 63.26 |
| Immediate B, normal | 24.70 / 27.73 | 30.54 / 36.79 | 39.45 / 47.72 | 38.66 / 45.09 | 74.76 / 58.96 |
| Immediate B, deferred | 19.42 / 15.26 | 21.55 / 19.18 | 35.72 / 29.53 | 30.30 / 30.82 | 68.44 / 45.70 |

Deferring dismissal improved the cue and display timings in all four pairs. The first cue signal arrived 3.73 to 18.89 ms sooner. The slowest repeat cue arrived 13.30 to 28.40 ms sooner. The worst repeat display gap fell by 14.26 to 24.19 ms. The first full waveform mounted 6.32 to 20.06 ms sooner with immediate Music replies. It mounted 8.77 to 13.51 ms later with held replies.

The separate close and forced host layout took 14.83 to 28.24 ms across 16 loads. That measurement starts with the incoming deck ready. It measures the close call and its next layout in one synchronous interval.

All 32 loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched all 8,502,272 stereo frames with zero streaming faults. All 32 early cues exceeded 16.67 ms.

## Time Profiler

One additional held-reply pair recorded four loads per mode. Before the first host layout, SwiftUI graph work fell from 700 of 747 running main-thread samples to 491 of 525. Stacks with a scroll view fell from 14 to one. The trace leaves the source of most of the graph work open.

All eight profiled loads kept the peer loop exact across another 2,111,488 stereo frames. The longest software render gap in the instrumented normal run was 18.92 ms.

## Focused checks

Five Release tests passed, including load ownership, dismissal with held transport and native cue readback. The iOS SDK parsed the diagnostic source. The separate fixture confirmed that the mounted button toggles the cue at both browser heights.

## Decision

Keep immediate browser dismissal in the app. Separate the cost of resizing the deck pair from the browser visibility update in the next layout probe. The incoming deck still misses the cue limit with the browser open. The reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1486` contains the diagnostic patch, executable digest, fixture check, profiles and replay logs. The repository check reports the same ten historical archive links as the baseline.
