# R1278 · Bound colour drawing to the sampled waveform

The first-load traces include waveform drawing during SwiftUI graph and layer work. The [cue replay](r1277-transport-window-cues.md) located four late first-load cues near transport commit.

The initial long-mix overview can have a short waveform opening and the complete set of section colours. The trial skips sections beyond the sampled columns before it builds their clips. It keeps one extra point for edge coverage. It uses the original path and section-count rules for the sections that reach the waveform.

A previous trial created each section path before it checked for empty shapes. [R1241](r1241-empty-waveform-paths.md)

## Verification

The partial and full overviews matched the control pixels at all four scales. Seven focused trial tests passed. The separate clipped-path test reported the same five 1× discrepancies on both builds.

The first hosted comparison matched 22 of 24 renders. Two images differed by at most one colour step per affected channel. The independent comparison matched all 24 renders. The same two one-step differences occurred between the trial runs.

The Mac replay pairs use the private 64-minute mix, saved preparation and four-second peer loop. They compare the two builds with both browser states and both run orders. First loads can reuse the Mac file cache.

| First-load measure | Held control | Held trial | Immediate control | Immediate trial |
| --- | ---: | ---: | ---: | ---: |
| Worst cue response | 23.26 ms | 28.45 ms | 17.96 ms | 24.83 ms |
| Cue responses over 16.67 ms | 2/4 | 3/4 | 2/4 | 1/4 |
| Worst queue interval ending after commit | 21.97 ms | 20.74 ms | 22.14 ms | 20.96 ms |

The slowest trial cue fell due at 155.95 ms. The transport committed at 143.74 ms. The cue handler waited 19.65 ms inside a 20.74 ms timer interval. SwiftUI reported the change at 184.40 ms. The control cue in that pair finished before its longest interval after commit.

All 64 repeat cues per build met 16.67 ms. All 144 timed loads kept the peer loop, 388,443 waveform bins, 168 sections and eight saved cues. The offline renderer reported zero read misses, missing frames and I/O errors.

## Decision

Restore the original renderer. The trial shortened the worst queue interval after commit for each source. The slowest first-load cue took longer with both source timings. Three focused tests passed after restoration.

The Mac replay used simulated input, an offscreen window and offline audio. The reported 13-second freeze and the eight-hour A10X set remain open. The iPad hold continues.

`TestBuilds/r1278` holds the trial patch, fixture and binary digests, pixel comparisons and paired logs.
