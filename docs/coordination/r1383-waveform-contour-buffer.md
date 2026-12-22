# R1383 Reuse the waveform contour buffer

[R1305](r1305-overview-contour-reuse.md) sampled section contour construction while the first cue waited after transport commit. The fallback renderer allocates a point array for each layer and clipped section. This trial reuses one array for the full paths and another for clipped paths within each draw. The paths keep the original points, order and clip boundaries. The buffer stays local to the draw.

## Exact paths and drawing cost

An optimised standalone check built the contours for the saved 64-minute mix. It used 2,224 columns and 168 saved section bounds. Both implementations produced identical `CGPath` values for all 507 paths.

| Thread CPU per draw | Control | Trial |
| --- | ---: | ---: |
| Median batch average | 270.86 µs | 260.60 µs |
| Worst batch average | 313.69 µs | 261.54 µs |

The check alternated versions across 16 pairs of 200 draws. The trial used less CPU in every pair. It timed path construction from previously sampled heights. The standalone check uses the Xcode macOS SDK and a workspace module cache.

The fallback waveform, margin, pending height, section boundary and raster motion tests passed. The clipped-pixel test found the same five 1× differences on the control and trial. They occurred at the same clip positions. The iOS SDK parsed the changed source.

## Private mix replay

The Mac replays the 64-minute mix against the four-second peer loop. Each process walks 448 catalogue steps before one first load and three repeats. The browser starts closed or partly open. The replay checks a cue due 18 ms after transport commit and an early cue due 4 ms after selection. The 16.67 ms limit and 512-frame render buffer apply.

### Cue due 18 ms after transport commit

Each cell lists the control followed by the trial. Headphone times start at the cue deadline. Full waveform times start at selection.

| Browser and run order | First changed headphone buffer | Worst repeat headphone buffer | First full waveform | Late cues |
| --- | ---: | ---: | ---: | ---: |
| Closed, control first | 15.43 → 14.32 ms | 11.83 → 10.98 ms | 71.17 → 72.03 ms | 0/4 → 0/4 |
| Closed, trial first | 22.79 → 2.82 ms | 8.70 → 8.19 ms | 62.31 → 68.68 ms | 1/4 → 0/4 |
| Partly open, trial first | 11.98 → 14.53 ms | 3.83 → 11.49 ms | 77.34 → 74.05 ms | 0/4 → 0/4 |
| Partly open, control first | 10.75 → 17.60 ms | 10.24 → 12.11 ms | 79.95 → 74.41 ms | 0/4 → 1/4 |

The trial removed one late first cue with the browser closed. It added one with the browser partly open. With the browser partly open, both first full waveforms arrived sooner. The first native cue waited 2.74 and 1.56 ms longer in those pairs.

### Cue due 4 ms after selection

| Browser and run order | First native cue | First changed headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: |
| Partly open, control first | 38.64 → 34.71 ms | 40.88 → 37.48 ms | 46.15 → 45.10 ms |
| Partly open, trial first | 39.30 → 34.46 ms | 41.75 → 42.09 ms | 47.06 → 47.69 ms |
| Closed, trial first | 21.40 → 22.77 ms | 30.36 → 31.08 ms | 32.03 → 33.71 ms |
| Closed, control first | 22.69 → 22.24 ms | 29.90 → 27.19 ms | 27.44 → 32.19 ms |

All 32 early cues missed the limit. In the partly open pairs, the first native cue entered the queue 3.93 and 4.84 ms sooner. With the browser closed, the worst repeat headphone buffer took 1.68 and 4.75 ms longer.

## Decision

Keep the existing contour builder. The trial lowered the isolated drawing cost and advanced the first waveform from the partly open browser. It delayed both post-commit first cues from that position. The closed-browser early repeats also lost time.

All 64 loads kept the exact source opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 15,336,960 stereo frames. The stream recorded zero read misses, missing frames and I/O errors. The reported freeze and physical A10X response remain open.

`TestBuilds/r1383` holds the trial patch, both executables, fixture digests, isolated timing data and replay logs. It also holds the clipped-pixel results and the first benchmark compile failure.
