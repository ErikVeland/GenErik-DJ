# R1419 Separate waveform mount from the first complete overview draw

[R1418](r1418-shared-waveform-index-bins.md) shortened index construction. The view that received all the waveform bins still mounted later in the partly open selection comparisons. This replay puts the worker, the complete bins marker and the first overview draw on one clock.

Both Mac modes use one Release executable. The diagnostic mode requests a 50 ms pause before each full index build. The probe records the index request, worker start and end, cache publication and Canvas draw. The draw marker records when the drawing closure returns. Physical display timing requires the iPad.

Each process walks 448 catalogue steps. It loads the private R1235 mix once and repeats it three times beside the four-second peer loop. The browser starts partly open. The replay checks immediate and 100 ms Music replies with the existing 512-frame software buffers and 16.67 ms cue limit. The selection comparison also runs without the trace to check its overhead.

## First-load chronology

Each time starts at selection. The table gives maxima across both run orders. The bins marker records the first loaded waveform view with all bins. The overview draw can occur in the pending view or the loaded view.

| Music reply and cue | Worker | Native cue acceptance | Index request | Loaded view with all bins | Exact overview draw |
| --- | --- | ---: | ---: | ---: | ---: |
| Immediate, after selection | Normal | 38.60 ms | 78.82 ms | 78.83 ms | 82.81 ms |
| Immediate, after selection | Held | 32.31 ms | 68.61 ms | 68.62 ms | 220.78 ms |
| Immediate, after deck request | Normal | 65.44 ms | 75.93 ms | 75.94 ms | 81.07 ms |
| Immediate, after deck request | Held | 61.27 ms | 71.42 ms | 71.42 ms | 214.63 ms |
| 100 ms, after deck request | Normal | 128.49 ms | 46.08 ms | 132.01 ms | 50.87 ms |
| 100 ms, after deck request | Held | 127.52 ms | 52.98 ms | 130.55 ms | 183.84 ms |

The native cue arrived before the index request on all eight traced first loads with an immediate Music reply. The normal worker took 0.73 to 1.36 ms to build the full index. With immediate replies, the exact overview drew 3.82 to 5.13 ms after the loaded view mounted with all bins.

With a delayed Music reply, the pending overview used the full index 81.14 to 92.54 ms before the loaded view mounted. The hold reversed that order. The actual worker pause lasted 127.53 to 149.45 ms across the held runs.

Each traced process built one full index. The 36 repeat loads reused it. The first callbacks in the two normal selection traces were 1.59 and 4.86 ms later than in their paired untraced runs. All eight cues in each group exceeded 16.67 ms.

## Verification and next boundary

Five focused Mac cases passed. All 56 private loads kept the exact opening, 388,443 bins, 168 sections and eight cues. The peer loop matched 13,442,048 stereo frames with zero read misses, missing frames or I/O errors. One normal run recorded an 18.93 ms software render callback gap.

Investigate the main-thread work before the cue handler and when the saved bins become visible. Keep the index worker policy. The reported freeze, physical A10X response and eight-hour set remain open. `TestBuilds/r1419` holds the probe patch, fixture and executable digests, timing and thread logs and replay results. The repository check found the same ten historical broken links.
