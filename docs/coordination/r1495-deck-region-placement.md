# R1495 · Place the calculated regions inside each tablet deck

[R1494](r1494-isolate-deck-resize.md) isolated part of the repeat cue delay to the combined deck resize. This trial uses the deck's existing layout values to place its heading, waveform and hotcue area, and overview. It replaces the vertical stack inside each deck. The two-deck split and library dismissal follow the current workspace path.

The trial applies to the two-deck tablet workspace. It keeps the existing child views, clipping, control bindings and animation modifiers. [R1453](r1453-tablet-deck-placement.md) previously changed placement of the outer deck pair. [R1354](r1354-workspace-deck-size.md) previously changed how each deck receives its size.

## Pixel check

A mounted Mac fixture holds a playing deck at a fixed playhead and shows a beat grid and two colour sections. It captures the closed, expanded, partly open, resized, returned and dismissed browser in portrait and landscape. All 12 workspace captures and all ten raster captures matched the archived control pixel for pixel. The playing deck kept the same phase, source frame and generation in the fixture.

Four focused tests passed for dismissal and waveform handoff. A separate Mac run passed the three rendering tests for restored deck headings, optional controls with the browser partly open and allocated deck control space. The iOS SDK parsed the changed source.

## Mounted replay

The control matches build 429. Each process walks 448 catalogue steps and loads the private 64-minute mix with the mounted slider in the same 208-entry playlist. It makes one first load and three repeats. The partly open browser starts at 346 points and closes on selection. The other deck plays a four-second loop.

The headphone cue falls due 4 ms after selection. The software audio block is 512 frames and the cue limit is 16.67 ms. Two pairs hold the Music reply for 100 ms and two use an immediate reply. Each reply mode runs in both orders.

Times are milliseconds. Each cell gives the first load and the slowest repeat. Time to host layout starts at selection. The display gap covers selection through transport commit.

| Run | Time to first host layout | Headphone cue | Display gap |
| --- | ---: | ---: | ---: |
| Held A, control | 21.99 / 25.47 | 39.29 / 42.67 | 33.93 / 40.20 |
| Held A, trial | 29.89 / 27.21 | 48.69 / 50.23 | 46.30 / 48.50 |
| Held B, trial | 15.66 / 28.19 | 22.79 / 51.56 | 25.85 / 45.40 |
| Held B, control | 26.36 / 33.91 | 38.40 / 52.94 | 41.28 / 50.99 |
| Immediate A, trial | 27.37 / 30.24 | 45.45 / 49.88 | 40.58 / 48.35 |
| Immediate A, control | 21.35 / 24.10 | 38.59 / 43.42 | 34.40 / 38.27 |
| Immediate B, control | 28.34 / 30.64 | 40.55 / 51.07 | 47.20 / 52.45 |
| Immediate B, trial | 27.41 / 23.31 | 42.84 / 42.77 | 38.90 / 37.97 |

The slowest repeat cue arrived 1.38 and 8.30 ms earlier in the two B comparisons. It took 7.56 and 6.46 ms longer in the two A comparisons. The longest wait for the first host layout on repeats changed in the same direction in each comparison. The first cue took longer in three of four comparisons.

All 32 loads restored the exact mix, 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,488,960 stereo frames with zero streaming faults. Every early cue exceeded 16.67 ms.

## Decision

Keep the build 429 deck stack. The direct layout preserved the placement of controls and waveforms. Its cue and display timings changed in both directions across the pairs. The cue deadline, reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1495` contains the patch, executable digests, captures, rendering checks and replay logs.
