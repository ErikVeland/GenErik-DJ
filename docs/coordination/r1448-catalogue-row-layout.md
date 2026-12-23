# R1448 · Profile catalogue row layout

The [R1447 replay](r1447-catalogue-clock-timeline.md) measured slow layout during catalogue scrolling. R1448 used Time Profiler to sample that layout while the R1235 catalogue, 64-minute mix and peer loop ran in the offline Mac replay.

## Main-thread profile

The longest queue interval took 77.80 ms. The main thread used 48.34 ms of CPU in that interval. One host layout call took 42.52 ms and used 36.95 ms of main-thread CPU. All 36 running samples inside that call included host layout. Of those, 28 included SwiftUI graph updates, 18 included lazy child updates and sizing, and one included the app's song row content.

The longest host layout call took 65.56 ms in a separate scroll step. It sat inside the 138.98 ms software display gap. During that gap, 100 of 122 running main-thread samples included host layout. The timeline check flagged the 494 software display intervals during the walk. The audio callback gap reached 17.79 ms at a different point in the walk.

The profiler attached after scrolling began and captured 12.05 of the 14.34 seconds of the walk. It captured the full longest queue, layout and display intervals. Four transport signposts put the trace on the replay clock, with offsets within 0.011 ms of each other. The replay matched 1,000,448 stereo frames on the peer deck.

## Row identity trial

The trial gives each lazy row its entry ID. In a playlist, each occurrence has its own ID. The current code uses the row index and wraps each row in a separate scroll ID. The trial retains that path for projections with duplicate row IDs.

Four focused Mac tests passed. A separate SwiftUI probe restored the second occurrence of a repeated track at the top of the view in both implementations. Both tracked the next visible row after a scroll event and reset to the top when cleared. The iOS source passed a syntax check.

## Private replay comparison

Eight processes ran the same 448-step catalogue walk at 32 ms per step. Each process loaded the mix once and repeated the load three times. Each implementation ran first once at each browser position. The peer loop, source, saved preparation, 512-frame software audio buffer and 16.67 ms cue deadline were the same.

| Browser at selection | Run order | Slowest layout step, control → trial | Longest display interval during walk, control → trial | First headphone buffer, control → trial |
| --- | --- | ---: | ---: | ---: |
| Partly open | Control first | 32.62 → 19.58 ms | 48.05 → 59.15 ms | 33.54 → 29.24 ms |
| Partly open | Trial first | 19.73 → 23.27 ms | 32.64 → 35.90 ms | 37.02 → 42.32 ms |
| Closed | Trial first | 21.12 → 23.17 ms | 33.71 → 34.74 ms | 25.79 → 33.73 ms |
| Closed | Control first | 22.75 → 20.85 ms | 32.44 → 31.58 ms | 25.93 → 29.06 ms |

All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer deck matched 7,940,608 stereo frames with zero read misses, missing frames or I/O errors. All 32 early headphone buffers exceeded 16.67 ms. Both implementations passed the timeline checks in all eight processes.

Set aside the row identity trial. The duration of the slowest layout step fell in two pairs and rose in two. The longest scroll display interval grew in three pairs. The first closed-browser headphone buffer took longer in both run orders. The reported freeze and A10X response remain open.

`TestBuilds/r1448` holds the native trace, source patch, executable digest, playlist probe, logs and timing summaries. It also retains the profiled display count failure and the initial local build error from Xcode's debug-symbol tool.
