# R1298 · Profile the first selection after catalogue browsing

R1297 stopped the closed tablet browser from rebuilding the song list. Its longest first-load queue interval still started at selection and took 35.17 ms. The earlier stationary and scroll replays used the same number of steps but took different amounts of time. [Closed browser comparison](r1297-closed-catalogue-requests.md), [Catalogue browsing replay](r1294-catalogue-scroll-replay.md)

The Mac replay uses `TDJ_MIX_REPLAY_BROWSE_STEP_MS` to set a fixed step interval. This check uses the private 64-minute mix and the four-second peer loop. Both modes take 448 steps at 44 ms intervals and render one 512-frame audio block per step. The scroll mode returns to the top before highlighting and loading the mix. Both start with the tablet browser expanded and use the detail load command.

The test runs one first load and three repeats per process. The system file cache can stay warm between processes. The 100 ms source hold keeps decoding outside the first callback window. A second comparison republishes the saved catalogue after selection, as in R1297. The test checks that the closed browser starts no projection for that revision.

The Mac marker records selection, the end of the first offline render and pending mount. It also records the first queue callback, source request and source reply. It emits the timestamps after the load. The stack analysis counts running samples on the main thread and omits 0.5 ms at each boundary. Stack categories can overlap.

## Matched-duration comparison

All eight processes took about 19.71 seconds for the 448 steps. The stationary runs saw ten row backgrounds. The scroll runs visited 3,594 and returned to the original offset. The second pair reversed the run order.

| Condition | First pending mount, range | First callback, range | Worst first queue gap | Worst repeat queue gap |
| --- | ---: | ---: | ---: | ---: |
| Stationary | 15.16 to 16.12 ms | 20.52 to 21.45 ms | 22.99 ms | 18.99 ms |
| After scrolling | 9.38 to 13.18 ms | 13.58 to 17.49 ms | 24.89 ms | 20.28 ms |
| Stationary with refresh | 13.97 to 16.33 ms | 19.11 to 21.67 ms | 25.10 ms | 21.08 ms |
| After scrolling with refresh | 21.13 to 22.89 ms | 34.98 to 36.42 ms | 36.42 ms | 20.96 ms |

The first callback came sooner after scrolling in both regular pairs. The injected refresh extended it by 21.40 and 18.93 ms after scrolling. With the list stationary, the refresh moved the callback 2.34 ms earlier in one pair. It moved it 1.15 ms later in the other.

## First callback after scrolling

With an injected refresh, the first callback took 34.98 and 36.42 ms. The source replied after 100.95 and 101.16 ms. The pending deck mounted at 21.13 and 22.89 ms. Each early host layout used more than 11 ms of main-thread CPU.

Between the first render and pending mount, all 40 sampled stacks contained a SwiftUI graph flush. Eight contained `BrowserView.songPane` or `BrowserView.songRow`, including seven in a `ForEach` child update. The row background counter still reported zero evaluations during the load. From mount to callback, all 26 samples contained a Core Animation commit and 24 included AppKit host layout. The two first callback windows contained zero matches for the full A10X watchdog stack.

## Verification scope

All 32 loads kept the peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Four first cue responses after transport commit exceeded 16.67 ms, including both scrolled refresh runs. The worst took 26.82 ms. All repeat cues met 16.67 ms. Three focused Mac tests passed.

The traced scroll runs logged about 3,600 URL-loading errors before the walk ended. The stationary runs logged ten. The mix and peer still matched their verified audio sources. The browser used the saved catalogue and the replay injected its refresh. The remaining song row construction, iPad freeze and physical A10X acceptance remain open.

`TestBuilds/r1298` holds the source patch, verification digests, launch settings, timings, traces and `summary.txt`.
