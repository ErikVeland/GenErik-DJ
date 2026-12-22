# R1424 Limit section paint to the waveform coverage

The overview can have every section while it still draws a short opening. The existing path prepares colour clips for every visible section. [R1241](r1241-empty-waveform-paths.md) checked for empty paths during paint. This trial excludes sections outside the decoded columns before it creates the colour regions.

The trial keeps the original rectangle for each section that can reach the contour. Its coverage includes a point at either end of the contour and room for antialiasing. The waveform still uses the same bins, timing and layer weights.

## Checks

The pixel check draws a synthetic opening and the saved R1235 mix at three scales. It compares the full mix and the 128-bin fallback separately. The timed Mac replay walks 448 catalogue steps and repeats the first private mix load three times. The other deck plays a four-second loop. Both modes use immediate Music replies and start with the browser partly open. The cue falls due 4 ms after selection or 5 ms after the deck request. The 512-frame software buffers keep the 16.67 ms cue deadline.

Four focused tests and the iOS SDK syntax check passed. The separate clipped-path test reported the same five 1× differences on the baseline and trial. The first private render stopped before drawing because its scratch waveform folder did not exist. The corrected fixture setup creates that folder before it copies the saved bins.

## Waveform draws

All 12 private mix render pairs matched pixel for pixel. The 128-bin fallback used one to three colour regions instead of 168. The full waveform used all 168 in both modes.

Each mode rendered the 996-point overview 12 times at 2×. The 128-bin fallback used 335.3 µs of median thread CPU on the baseline and 148.8 µs in the trial. Its largest render fell from 398.3 to 175.2 µs. The full-waveform medians were 1,169.0 and 1,162.1 µs.

## Playback replay

The table gives the worst times across both run orders. Callback and waveform times start at selection. The headphone time starts at the cue deadline.

| Cue schedule | Paint regions | First callback | First full waveform | First headphone buffer | Late buffers |
| --- | --- | ---: | ---: | ---: | ---: |
| 4 ms after selection | All visible | 35.32 ms | 69.35 ms | 40.46 ms | 8/8 |
| 4 ms after selection | Within coverage | 37.13 ms | 76.56 ms | 44.09 ms | 8/8 |
| 5 ms after deck request | All visible | 42.15 ms | 78.29 ms | 24.07 ms | 3/8 |
| 5 ms after deck request | Within coverage | 43.03 ms | 79.47 ms | 22.79 ms | 3/8 |

In the selection pairs, the trial delayed the first callback by 1.81 to 5.51 ms. The first full waveform mounted 7.19 to 7.81 ms later. One trial process recorded a 16.99 ms software render gap.

All 32 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 7,686,656 stereo frames with zero read misses, missing frames or I/O errors.

## Decision

Keep the current waveform paint. The reported freeze and physical A10X response remain open.

`TestBuilds/r1424` holds the trial patch against `73b6df2a`, executable and fixture digests, clipping results and paired replay logs.
