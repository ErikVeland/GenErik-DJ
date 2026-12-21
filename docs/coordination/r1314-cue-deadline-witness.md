# R1314 · Time the cue before and after the main queue

The [R1313 replay](r1313-fixed-hotcue-slots.md) still found late first cues with the fixed pad list. The saved phase logs showed that the cue method itself took about a quarter of a millisecond. The new replay probe records when a worker reaches the same deadline as the main queue. It also records the first native command submission during the cue handler.

With `TDJ_MIX_REPLAY_CUE=commitWindow` and `TDJ_MIX_REPLAY_CUE_AFTER_COMMIT_MS`, set `TDJ_MIX_REPLAY_CUE_DISPATCH=main` to observe the main timer and the worker in parallel. Set it to `worker` to have the worker enqueue the same handler on the main queue. Both routes use the same model action and SwiftUI observer.

The test checks the worker and main thread IDs, the native submission order, the cue state and the existing media and preparation conditions. The SwiftUI observer records when the view reads and reports the updated state. Physical touch, display scan-out and audible cue timing require device measurements.

## Matched Release replay

Each fresh process walked 448 catalogue steps, refreshed the catalogue during loading and made one first load and three repeats. Deck A loaded the private R1235 64-minute mix while deck B played a four-second loop. The test requested the cue 18 ms after transport commit. Run order reversed for both the immediate source and the source held for 100 ms.

| Measured interval | Eight first cues | 24 repeat cues |
| --- | ---: | ---: |
| Deadline to worker wake | 0.29 to 1.06 ms | 0.09 to 1.11 ms |
| Deadline to main handler | 10.51 to 14.82 ms | 0.10 to 1.11 ms |
| Handler to first native submission | 2.12 to 3.42 µs | 2.87 to 10.04 µs |
| Native submission to SwiftUI observation | 7.01 to 8.08 ms | 0.76 to 1.49 ms |
| Deadline to SwiftUI observation | 17.72 to 22.90 ms | 0.95 to 2.47 ms |

All eight first cues exceeded 16.67 ms. All 24 repeat cues met it. When the worker enqueued the cue, the main handler still took 9.66 to 11.88 ms to start after the worker woke. Main thread 259 handled every cue. The first native submissions reached the command queue 10.52 to 14.82 ms after the deadline.

On the first loads, the test view read the new state 0.31 to 0.54 ms after native submission. Its `onChange` callback ran 6.51 to 7.77 ms later. The first-load budget therefore includes both the wait for the handler and the SwiftUI update. The first native submission measures queue acceptance. Audible timing needs a separate render or output measurement.

## Verification scope

Four focused Release tests passed. The original timing mode also passed the four-load replay with the probe off. All 36 private mix loads kept the source opening, four-second peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The repository check found the same ten broken links in the historical Traktor notes.

`TestBuilds/r1314` holds the verified fixture inputs, source and binary digests, replay settings, phase logs and matched results. The reported 13-second freeze and eight-hour physical A10X acceptance remain open.
