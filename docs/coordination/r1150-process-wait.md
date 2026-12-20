# R1150 · Process activity during the long Mac pause

An independent observer read the Swift test process's CPU counters and thread states on the Mac. The observer used the system uptime clock to align those readings with each selection. It did not change the app or the test binary.

The test ran on `96d56a143`. Each run selected the [two local mix sources](r1142-library-replay.md) 60 times with the tablet panel policy, the saved catalogue and the peer loop. The profiler sampled the Swift test process every 3 ms for 24 seconds. The two controls used only the independent observer.

| Profiler start after test helper detection | Worst callback interval up to commit | Worst interval ending after commit | Worst transport time |
| --- | ---: | ---: | ---: |
| No profiler | 26.39 ms | 19.15 ms | 76.03 ms |
| 2.4 s | 33.55 ms | 1,663.59 ms | 74.13 ms |
| 5.4 s | 78.32 ms | 23.31 ms | 122.54 ms |
| No profiler | 24.19 ms | 17.93 ms | 74.27 ms |
| 5.4 s | 34.05 ms | 18.67 ms | 81.67 ms |
| 2.4 s | 43.44 ms | 18.54 ms | 114.63 ms |

In the first profiled run, the second selection lost timer service from 66.29 ms to about 1,730 ms. Transport committed at 71 ms. From 89.36 ms after selection, the observer recorded 222 consecutive readings with identical process CPU time. Every reading showed all 36 threads waiting. The interval spanned 1,619.12 ms and began 573.92 ms after the sampling request. The observer itself went at most 7.60 ms between readings during that run.

The Mac reported waiting threads. It did not report a stopped thread. The readings rule out sustained CPU work in the test process for most of this gap. They do not identify the cause of the wait. The repeat with the same profiler start did not reproduce it. In the [previous profile](r1147-cue-response.md#separate-sampler-run), transport submission itself waited. Treat both incidents as open. Keep these measurements separate from the earlier A10X display stalls.

All 360 selections preserved the playing loop and matched each file opening. The offline renderer reported no read misses, missing frames or I/O errors. Stream memory returned to zero. Physical touch, visible updates on both displays, external sound and the eight-hour set remain unverified.

The saved A10X build 414 profile includes 17 main-thread samples in the [mix hint lookup](r1148-mix-hints.md) across the entire trace. These samples do not attribute the long pause to that search.

The local evidence is in `TestBuilds/r1150`. See `source.txt`, `Observe.c`, `check.py`, `report.py`, `gaps.py`, `states.log`, `idle.log` and the files for each run. The analysis uses time differences in the total process counter and the thread states. It does not use the separate first-thread CPU column.
