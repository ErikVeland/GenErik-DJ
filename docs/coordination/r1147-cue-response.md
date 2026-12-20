# R1147 · Headphone cue during a load

The [Mac replay](r1146-panel-replay.md) can schedule a headphone cue on the playing deck four milliseconds after selection. Set `TDJ_MIX_REPLAY_CUE=1` in window mode. The timer starts at the scheduled input time. The test checks when the main queue runs the action, when SwiftUI observes the new mixer value and whether the transport accepted the change. The observer reads the same property as the headphone button. It cannot check physical contact, pixels on screen or sound at the outputs.

## 80 selections with the tablet panel policy

The first and last runs each included 20 cues. Neither middle run sent cues. All 40 actions reached SwiftUI before transport commit on the other deck. Each run preserved the playing loop, matched all file openings and released the stream buffers. The offline renderer reported no read errors, misses or missing frames.

| Time in ms | Median | 95th percentile | Worst |
| --- | ---: | ---: | ---: |
| Scheduled cue to handler | 14.04 | 15.51 | 16.17 |
| Scheduled cue to SwiftUI change | 22.55 | 24.33 | 25.02 |
| Main queue gap before commit with cue | 18.86 | 23.90 | 27.86 |
| Main queue gap before commit without cue | 19.20 | 23.25 | 28.67 |
| First offline audio block without cue | 0.07 | 0.08 | 0.08 |
| End of block to first timer callback without cue | 5.49 | 5.96 | 6.17 |
| Main thread CPU in that interval | 5.18 | 5.59 | 5.83 |

The first offline render accounts for little of the time after layout. The [earlier 35 ms interval](r1146-panel-replay.md) did not recur in these four runs.

## Separate sampler run

The Mac sampled the test process for 24 seconds at a 3 ms interval. The second selection had a 1,733.22 ms main queue gap starting 66.34 ms after selection. Registration finished at 69 ms. The request to load the track started in that same millisecond. The transport request started at 1,799 ms and committed at 1,823 ms. An independent process saw a worst wake interval of 45.81 ms. That process cannot establish whether the sampler suspended the target.

The main thread sample tree included the linear search in `applyAnalysisHintIfNeeded` and mirrored waveform drawing. The hint runs after transport commit. It cannot explain the pause before this transport request. The aggregate sample tree cannot locate the exact work during the pause. Compare the search separately and investigate the interruption with a clock inside the process. Treat the stall as unresolved.

See `TestBuilds/r1147` for `source.txt`, `cue.log` (initial compiler error), `explicit.log` (three focused checks), the four `tablet` logs and patches, `comparison.txt`, `observe.py`, `sampled.log`, `sampled.json`, `sampled.sample` and `frames.txt`.
