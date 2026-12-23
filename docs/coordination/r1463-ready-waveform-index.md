# R1463 · Retain the ready waveform index without publishing it again

The overview can draw from the exact shared index on its first frame. Its view task can then load the same index and publish drawing state again. Saved Music overviews often reach the view with the index already ready. [R1457](r1457-repeat-music-overview.md)

The trial keeps a reference to the exact index that the drawing already has. This keeps the pixels available after the shared cache evicts its copy. When an index needs preparation, the existing worker builds it. The view publishes the new index so it replaces the opening. Source, duration and waveform settings still govern index reuse.

With audio held, the private R1235 mix matched all 1,024 overview ranges on cold, warm and cache-evicted loads. The mounted Mac overview moved its cursor after the shared cache cleared. When the cursor returned to its initial state, all pixels matched. The shared entry stayed evicted through both draws.

## Paired replay with the first holder

Both paired comparisons use R1462 source (`27247077`). Each Mac process walked 448 catalogue steps, then loaded the mix once and repeated the load three times. The peer played its four-second loop. The mounted headphone cue was due 4 ms after selection. The replay used 512-frame software buffers and the 16.67 ms cue limit.

Times are in milliseconds. Each cell gives baseline then trial. Display gaps are the longest intervals that overlap the phase from selection to transport commit. Full-waveform times end when the loaded view mounts with all bins.

| Browser and run order | First display gap | Worst repeat display gap | First full waveform | First headphone buffer |
| --- | ---: | ---: | ---: | ---: |
| Partly open, baseline first | 46.66 → 38.73 | 54.08 → 50.42 | 91.83 → 85.91 | 40.99 → 45.66 |
| Partly open, trial first | 46.24 → 43.82 | 52.42 → 44.94 | 94.37 → 87.75 | 43.21 → 46.62 |
| Expanded, baseline first | 25.28 → 27.39 | 28.08 → 32.56 | 70.20 → 84.45 | 19.85 → 34.91 |
| Expanded, trial first | 25.04 → 27.36 | 26.20 → 32.72 | 77.98 → 84.33 | 28.61 → 30.30 |

With the browser partly open, the first native cue arrived 4.19 to 4.72 ms sooner. Both first headphone buffers arrived later. The renderer applied every cue by the first available block. The first full waveform took 6.35 to 14.25 ms longer with the browser expanded.

All 32 loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer master matched 8,403,968 stereo frames with zero streaming faults. All headphone buffers missed the limit.

## Lazy holder

The second trial gives the index holder the lifetime of the mounted view. Both variants passed six focused Mac tests and the same pixel check after eviction. The tests check source identity, first draw, index retention and notification when a new index arrives.

| Browser and run order | First display gap | Worst repeat display gap | First full waveform | First headphone buffer |
| --- | ---: | ---: | ---: | ---: |
| Expanded, baseline first | 25.65 → 25.28 | 36.08 → 31.32 | 73.03 → 70.78 | 30.12 → 29.53 |
| Expanded, trial first | 29.00 → 26.47 | 31.78 → 35.45 | 86.64 → 77.98 | 33.65 → 27.79 |
| Partly open, baseline first | 46.87 → 48.05 | 51.46 → 53.34 | 100.67 → 96.44 | 47.14 → 40.37 |
| Partly open, trial first | 50.59 → 49.48 | 50.88 → 47.90 | 97.92 → 94.71 | 53.27 → 46.38 |

The first full waveform arrived 2.25 to 8.66 ms sooner in all four pairs. Native audio accepted the first cue 1.55 to 3.87 ms sooner. The first headphone buffer arrived 0.59 to 6.89 ms sooner. The worst repeat display gap fell in two pairs and grew in two. All 32 headphone buffers exceeded 16.67 ms. Each cue took effect by the first render block that started after native acceptance.

All 32 loads opened the exact source and restored the full preparation. The peer matched 8,382,464 stereo frames with zero streaming faults.

## Build 423 source check

The final code uses the lazy holder and publishes a drawing revision when the worker supplies a new index. Six focused tests passed on the combined source. The iOS SDK parsed both changed source files. The mounted overview again matched exactly after index eviction. A fresh view rebuilt its own complete index and returned to the same pixels.

All eight mounted loads on build 423 source (`f65c7e3c`) restored the exact source and full preparation. The peer matched 2,131,968 stereo frames with zero streaming faults. All eight headphone buffers exceeded the cue limit. The reported freeze, cue deadline and physical A10X response remain open.

Local evidence in `TestBuilds/r1463` includes the patches, executable digests, the mounted pixel checks and paired timing logs.
