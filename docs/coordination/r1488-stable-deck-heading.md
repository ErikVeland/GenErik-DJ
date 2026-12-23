# R1488 · Keep the deck heading independent of waveform height

[R1487](r1487-isolate-deck-resize.md) isolated work from the deck resize during live dismissal. This trial moves the heading into its own view. It receives the heading height, the title-width threshold and the horizontal waveform bounds. The section colours use the same beat axis. The heading no longer receives the waveform height.

## Visual check

The Mac fixture loads a playing deck with a grid and two prepared sections. The harness captures the closed, expanded, partly open and dismissed browser in portrait and landscape. All eight trial captures matched the baseline pixel for pixel. A second baseline run also matched all eight. The playing deck retained its phase, generation and source frame during the held-playhead capture.

## Private mix replay

The baseline Release executable matches the application and tests at `c2442f56`. The trial applies the heading patch to that source. Each run walks 448 catalogue steps and uses the mounted Load slider in the same 208-entry playlist. The partly open browser starts at 346 points. The peer plays its four-second loop through one first load and three repeats.

The mounted headphone cue falls due 4 ms after selection. The software audio buffer remains 512 frames and the cue limit is 16.67 ms. Two paired comparisons hold the Music reply for 100 ms. Two use an immediate reply. Each mode runs in both orders.

## Timing

Times are in milliseconds. Resize measures the move to the partly open height before selection. For the other columns, each cell gives the first load and the slowest repeat. Layout and waveform timing start at selection. Cue timing starts at the scheduled cue time. The display gap covers selection through transport commit.

| Run | Worst resize | Time to first host layout | Cue signal | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: | ---: |
| Held A, baseline | 37.23 | 27.07 / 32.76 | 41.30 / 51.50 | 42.77 / 47.11 | 122.82 / 113.39 |
| Held A, trial | 29.79 | 27.54 / 26.01 | 43.95 / 45.76 | 39.20 / 48.00 | 118.71 / 112.79 |
| Held B, trial | 31.62 | 27.00 / 27.84 | 47.51 / 49.38 | 42.74 / 43.29 | 125.91 / 112.65 |
| Held B, baseline | 31.52 | 23.22 / 22.75 | 35.41 / 43.88 | 33.75 / 35.30 | 119.62 / 124.96 |
| Immediate A, trial | 31.39 | 30.22 / 29.91 | 46.98 / 47.76 | 44.67 / 46.55 | 80.05 / 63.24 |
| Immediate A, baseline | 36.76 | 30.31 / 25.90 | 49.16 / 48.18 | 45.81 / 46.48 | 80.04 / 58.25 |
| Immediate B, baseline | 36.16 | 28.42 / 22.45 | 43.87 / 47.12 | 39.52 / 38.90 | 81.65 / 52.94 |
| Immediate B, trial | 32.97 | 29.30 / 30.19 | 48.30 / 48.72 | 46.01 / 50.35 | 80.16 / 64.67 |

The trial delayed the first cue by 2.65 to 12.10 ms in three pairs. The worst repeat display gap grew by 0.07 to 11.45 ms in all four pairs. The first full waveform timing changed direction between run orders.

All 32 timed loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched all 8,497,664 stereo frames with zero streaming faults. All 32 early cues exceeded 16.67 ms.

## Time Profiler

An additional held-reply pair recorded four loads per version. Between selection and the first host layout, the running main-thread sample count rose from 964 to 1,124. SwiftUI graph samples rose from 901 to 1,060. Stacks with deck controls fell from 18 to 15. The trial added two sampled stacks containing the heading in that interval. The smaller input set did not shorten the graph update.

All eight profiled loads kept the peer loop exact across another 2,132,480 stereo frames.

## Focused checks

Six Release tests passed for raster reuse, browser dismissal, load ownership and native cue readback. The iOS SDK parsed both trial source files.

## Decision

Keep the current heading. The trial covered the source before the native loader-direction change that went into build 429. That build awaits physical confirmation of the Deck A fix. The resize cost, cue deadline and reported freeze remain open. [Build 429](../testing/builds/429.json)

`TestBuilds/r1488` contains the rejected patch, executable digests, captures, profiles and replay logs. The repository check reports the same ten historical archive links as the baseline.

## Build 429 Mac baseline

The next baseline uses `3004a4f5`, which has the same application and test source as signed build 429. Six focused Release tests passed across 13 cases. They cover off-centre travel in both directions, keyboard resize, stale selection, leaving cover recommendations for the ordinary library and protection of an active deck. [Build 429](../testing/builds/429.json)

Deck A accepted the mounted Load gesture on all eight offline private mix attempts. Each load restored all 388,443 waveform bins, 168 sections and eight cues. The Deck B loop matched 2,128,384 stereo frames with zero streaming faults. The slowest cue reached the headphone signal in 45.04 ms with the Music reply held and 57.13 ms with the immediate reply. All eight exceeded 16.67 ms.

The AppKit gesture and native-contact tests establish a fresh Mac baseline. Physical Deck A load acceptance remains open. The frozen executable, source reference, settings and raw logs are in `TestBuilds/r1488/build-429`.
