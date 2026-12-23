# R1454 · Prepare the full saved overview before publication

A Music load could publish all saved waveform bins before the overview had its range index. The bounded drawing fallback used only the first 128 bins. This left most of a long recording empty on the first overview draw.

The regression checks a held Music source, then continues or cancels the load. Both cases reproduced the opening-only overview with the existing code. The offline private check reproduced the same behaviour for the R1235 mix. The preview held 388,443 bins, and its first overview query matched zero of 1,024 ranges against the complete index.

The change prepares the index on the existing background worker before the cold saved preview publishes its bins. It prepares indexes that fit the existing cache budget and exceed the bounded drawing window. Audio opening and transport run independently.

The same private check used all 388,443 bins and matched all 1,024 ranges while the source was held. Five focused Mac tests passed across ten cases. They cover cancellation, saved-waveform recovery, stale reads, exact first-draw coverage and the cache trim. The iOS SDK parsed the changed Swift files.

## Private mix replay

The Mac walked 448 catalogue steps, then loaded the mix once and repeated it three times beside a four-second peer loop. The cue fell due 4 ms after selection. The replay used the existing 512-frame software buffer and 16.67 ms cue limit. Each cell gives the current build followed by the change.

| Browser and run order | First display gap during handoff | Longest repeat display gap during handoff | First headphone buffer | Longest repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: |
| Partly open, current first | 38.54 → 36.34 ms | 47.78 → 45.71 ms | 41.23 → 42.47 ms | 54.34 → 52.13 ms |
| Partly open, change first | 37.28 → 35.92 ms | 46.75 → 45.32 ms | 44.88 → 35.61 ms | 53.84 → 50.17 ms |
| Closed, current first | 27.04 → 27.38 ms | 28.58 → 29.24 ms | 29.18 → 32.24 ms | 33.19 → 30.17 ms |
| Closed, change first | 35.74 → 30.72 ms | 28.97 → 29.05 ms | 26.96 → 39.98 ms | 35.63 → 36.03 ms |

The waveform view mounted with the full bin count 1.88 and 5.10 ms later on the two partly open first loads. Both partly open pairs had shorter selection-to-commit display gaps, for the first load and the slowest repeat.

All 32 loads retained the exact source opening, 388,443 bins, 168 sections and eight cues. The peer matched 7,942,144 stereo frames with zero streaming faults. All 32 early headphone buffers missed the limit. All eight runs passed the timeline checks.

## Closed-browser recheck

The closed-browser pairs ran again in both orders with the same executables. The first native cue moved by less than 0.6 ms in both pairs. The first headphone buffer took 32.12 → 29.97 ms with the current build first. In reverse order it took 27.20 → 34.94 ms.

All 16 recheck loads passed the source, waveform and timeline checks. The peer matched another 3,952,640 stereo frames with zero streaming faults. All 16 early headphone buffers missed the limit.

Keep the prepared index for its exact first overview and the shorter partly open display gaps. Closed-browser headphone timing remains mixed. The reported freeze, early Mac cue deadline and physical A10X response remain open.

`TestBuilds/r1454` holds the failing baseline test, input and executable digests, the held-source check and both paired replay logs.
