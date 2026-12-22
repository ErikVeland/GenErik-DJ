# R1399 Measure a separate browser dismissal

[R1398](r1398-preview-dismissal-ownership.md) removed a redundant Music preview task. The partly open browser still produced late headphone cues. [R1395](r1395-host-layout-boundaries.md) found SwiftUI graph work before the host layout call and layer commits after it. This comparison separates the pending deck update from the resize.

One Mac test executable runs both paths with the tablet browser half open. The combined path closes the browser during selection. The split path publishes the same pending load immediately and requests dismissal 55 ms later, using the captured browser presentation. The replay holds the Music source reply for 100 ms in both paths. The split replay checks that the pending view mounted before dismissal and that the source still waited when dismissal started.

Each process walks 448 catalogue steps before opening the private R1235 mix once and repeating the load three times. The other deck keeps its four-second loop. The cue falls due 4 or 59 ms after selection. Both paths use 512-frame software buffers and the existing 16.67 ms deadline. Each path runs first once for each deadline.

## Direct comparison

Times are the worst in each group across both run orders. The combined path comes first in each cell.

| Cue deadline from selection | Load | First queue callback | Longest gap through writes | Headphone buffer after cue deadline | Late buffers |
| --- | --- | ---: | ---: | ---: | ---: |
| 4 ms | First | 36.52 → 23.27 ms | 36.49 → 26.42 ms | 36.35 → 28.63 ms | 2/2 → 2/2 |
| 4 ms | Repeat | 43.71 → 24.90 ms | 43.68 → 36.20 ms | 49.46 → 24.29 ms | 6/6 → 6/6 |
| 59 ms | First | 41.04 → 23.78 ms | 41.01 → 29.89 ms | 11.31 → 23.31 ms | 0/2 → 2/2 |
| 59 ms | Repeat | 42.06 → 24.36 ms | 42.04 → 39.99 ms | 8.35 → 37.85 ms | 0/6 → 6/6 |

The pending view mounted at 17.98 to 25.47 ms with the combined path and at 10.69 to 16.42 ms with the split path. Music received the source request within 0.45 ms on both paths. The longest gap began at selection in 15 of 16 combined loads. It contained the separate dismissal in 12 of 16 split loads. All eight cues due at 59 ms missed the limit with split dismissal. In those eight cases, the command was already late when the native queue accepted it.

All 32 loads retained the exact audio opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 7,695,360 stereo frames. There were zero read misses, missing frames and I/O errors.

## Main-thread profile

Time Profiler recorded four loads per path with the cue due at 59 ms. The separate dismissal took 22.79 to 30.95 ms to reach its queued callback. On main thread 7283225, 103 of 104 running samples in that interval included SwiftUI graph work or a Core Animation commit. Graph work appeared in 61 samples, layer commits in 45, host layout in 18 and waveform drawing in two. Categories can overlap.

All four combined cues met the limit. All four split cues missed it. Both paths retained the saved preparation and matched another 1,924,096 stereo frames. The 32 direct loads are the timing baseline.

## Decision

Keep dismissal during selection. Deferring it shortened the first queue gap and delayed the later cue. The split path placed the later stall before the held audio reply. The profile puts that interval in graph and layer work during the resize. Attribution to an individual view or layer remains open.

Six focused Mac timing cases passed. `TestBuilds/r1399` holds the temporary replay patch, source and fixture digests, executable, traces and logs. The test path stayed in the replay. The reported freeze and physical A10X response remain open.
