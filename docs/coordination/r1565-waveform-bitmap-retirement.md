# R1565 · Release old waveform bitmaps off the main thread

[R1564](r1564-browser-dismissal-timing.md) located the early Mac cue delay after the browser closes. A review of the [R1562 traces](r1562-tablet-load-spring-profile.md) found running main-thread stacks that free waveform bitmap data before the first host layout. These stacks include `destroy for WaveformRasterWindow` and `image_finalize`. They appeared in 46 samples from the partly open browser and seven from the expanded browser. Each group covers eight loads.

The trial gives each cached bitmap the app’s existing background ownership. The current presentation shares that owner with the cache until the layer changes its contents. The cache still checks the same recording, geometry and visible strips. It keeps the existing budget for the previous height.

The release check creates a bitmap with a release callback. It evicts the bitmap while a presentation still uses it, then checks the callback after the presentation ends. The layer tests compare the same image references and positions through movement, loop wraps and a resize.

## Verification

Eleven Mac Release tests passed across 12 cases. The release callback ran off main after the presentation ended. The iOS SDK parsed both changed application files. The first Mac build needed permission to generate test symbols. The retry used the same source patch.

The network-denied Mac replays compare `234fa846` with the trial. Each process walks 448 catalogue steps, opens the same 208-entry playlist and selects the authorised R1235 mix with the mounted tablet Load slider. The partly open browser starts at 346 points. Each process runs one first load and three repeats. The peer plays a four-second loop.

The replay schedules the headphone button 4 ms after Load release. It uses 512-frame software blocks and the existing 16.67 ms limit. Both builds run first for each Music reply condition.

## Mounted timing

Each cell gives the first load and the slowest repeat in milliseconds. Cue time starts at the deadline. Waveform time starts at selection. The display interval covers selection through transport commit.

| Reply and order | Cue, control → trial | Display interval, control → trial | Full waveform, control → trial |
| --- | ---: | ---: | ---: |
| Held, control first | 37.52 / 47.38 → 46.98 / 40.75 | 35.92 / 50.58 → 44.65 / 34.03 | 123.03 / 125.29 → 118.43 / 124.83 |
| Held, trial first | 43.14 / 52.09 → 43.11 / 56.96 | 42.60 / 50.43 → 43.11 / 51.68 | 118.11 / 116.24 → 119.30 / 113.98 |
| Immediate, control first | 41.66 / 55.32 → 43.91 / 52.66 | 38.33 / 49.36 → 41.15 / 47.69 | 80.32 / 66.98 → 74.38 / 65.72 |
| Immediate, trial first | 33.28 / 52.39 → 46.49 / 50.23 | 34.18 / 46.25 → 47.84 / 42.45 | 69.35 / 64.16 → 82.38 / 60.24 |

The slowest repeat waveform arrived 0.46 to 3.92 ms sooner in all four pairs. The first cue took 2.25 and 13.21 ms longer in the immediate pairs. The held runs split on the slowest repeat cue. Every early cue exceeded 16.67 ms.

All 32 loads kept the source exact and reopened all 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,595,456 stereo frames with zero stream faults.

## Main-thread profile

Time Profiler sampled separate held-reply replays. Both runs kept the full waveform and exact peer audio. The eight loads matched another 2,145,280 stereo frames with zero stream faults. The first trial cue arrived 11.79 ms sooner in the profiled run. Every early cue still exceeded 16.67 ms.

| Main-thread samples across four loads | Control | Trial |
| --- | ---: | ---: |
| Running between selection and first layout | 888 | 745 |
| SwiftUI attribute graph in the same interval | 821 | 702 |
| Bitmap finalisation under raster window cleanup in the same interval | 19 | 0 |
| Core Animation commit between layout return and cue entry | 291 | 327 |

The trial removed the sampled main-thread bitmap finalisation stacks. SwiftUI graph work and Core Animation commits remained in the cue path. The sample counts describe the profiled loads and do not give exact time per operation.

## Decision

Keep the current bitmap lifetime on `main`. The candidate slowed the first cue in both immediate-reply comparisons. Archive the tested source at `41183ab9`.

`TestBuilds/r1565` holds the verified executable, exact source patch, timing logs, trace exports and focused checks. The repository check found the same ten historical archive links. The reported A10X freeze, physical touch response and eight-hour set remain open.
