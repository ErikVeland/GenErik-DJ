# R1491 · Skip the neutral paint pass inside one waveform section

[R1490](r1490-peer-raster-resize.md) tested smaller bitmaps during browser dismissal. This trial keeps exact-size strips and removes one paint pass when a single colour section covers the whole strip. The neutral pass normally draws three paths through an empty clip in this case. The coloured pass uses the same paths, clip, palette and opacity as before.

Strips that cross section boundaries use the existing draw order. The trial keeps the same bitmap size, cache and touch routes.

## Pixel and raster check

An offline Mac probe compared 1,056 bitmap pairs byte for byte. It verified the private mix source and used all 388,443 saved waveform bins and 168 sections. It sampled section centres and boundaries at 1×, 2× and 3×. It also covered the decoded opening, the neutral waveform, a synthetic three-band signal and overlapping colour sections. Every bitmap matched.

In the first timing pass, section centres and boundaries mostly ran in opposite orders. That pass matched the pixels, but warmed rendering caches could affect its timing comparison. The recheck ran both orders for every bitmap. The median paired saving for the slower draw of each fully covered private strip fell to 0.025 to 0.034 ms. At the 259-point height, the slowest fully covered draw took 6.107 ms with the control and 6.111 ms with the trial.

## Mounted replay

The control matches build 429. Each run walks 448 catalogue steps and selects the private mix once, then three more times, from the mounted slider in the same 208-entry playlist. The other deck plays its four-second loop. The browser starts partly open at 346 points and closes on selection.

The cue falls due 4 ms after selection. Both versions use 512-frame audio blocks and the 16.67 ms cue limit. Two pairs hold the Music reply for 100 ms and two use an immediate reply. Each reply mode runs in both orders.

Times are milliseconds. Each cell gives the first load and the slowest repeat. The display gap covers selection through transport commit. Full waveform time starts at selection.

| Run | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held A, control | 43.57 / 45.20 | 45.22 / 44.67 | 120.24 / 116.60 |
| Held A, trial | 47.73 / 45.62 | 43.87 / 40.69 | 126.77 / 113.39 |
| Held B, trial | 36.77 / 46.90 | 40.32 / 44.70 | 118.91 / 113.08 |
| Held B, control | 41.59 / 43.41 | 39.99 / 37.78 | 118.12 / 116.82 |
| Immediate A, trial | 50.20 / 56.57 | 50.84 / 51.30 | 88.76 / 69.47 |
| Immediate A, control | 40.39 / 51.68 | 40.72 / 47.80 | 81.40 / 63.94 |
| Immediate B, control | 41.30 / 53.04 | 44.94 / 49.42 | 81.90 / 61.22 |
| Immediate B, trial | 42.38 / 50.62 | 42.12 / 45.83 | 86.17 / 65.00 |

The slowest repeat cue took 0.42 to 4.89 ms longer in three pairs and arrived 2.42 ms earlier in one pair. All 32 loads reopened the exact mix with all 388,443 waveform bins, 168 sections and eight cues. The peer matched 8,493,568 stereo frames with zero streaming faults. Every early cue exceeded 16.67 ms.

Six focused Mac Release tests passed. The bitmap test checks that a fully coloured strip matches the same region of a strip with a colour boundary. The iOS SDK parsed the changed source.

## Transparent row probe

A separate offline probe drew into a shorter bitmap by omitting transparent rows above and below each waveform. It kept the original horizontal sampling and waveform coordinates. The peak waveform strips at the closed-deck size used a median of 380 of 518 rows. The discarded rows were transparent in all 1,056 comparisons.

The shorter render matched 176 bitmaps exactly. The largest difference was two levels in an 8-bit channel. At the closed-deck size, at most 152 channel values changed in a bitmap. This probe measures bitmap pixels only.

## Decision

Keep the build 429 paint path. The cue deadline, reported freeze and physical A10X acceptance remain open. `TestBuilds/r1491` retains the trial patch, binary digests, both drawing orders, transparent-row comparisons and raw mounted replay logs.
