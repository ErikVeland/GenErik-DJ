# R1303 · Test retaining overview cue order

The R1302 Release profile sampled the sort of the overview cue flag slots while the first headphone cue waited. The flag canvas sorted keys and looked up each cue on every draw. The trial prepared an ordered list each time the deck published a different cue bank. [Optimised catalogue replay](r1302-optimised-catalogue-replay.md)

## Isolated ordering checks

The check used the eight saved R1235 cue slots. It timed the ordering and iteration in optimised Mac code. It used the same positions and cue values for both paths.

| Median thread CPU per operation | Original sort on draw | Order at publication |
| --- | ---: | ---: |
| Draw with the bank already published | 129.81 ns | 4.69 ns |
| Publish and draw once | 128.21 ns | 189.71 ns |
| Publish and draw twice | 265.41 ns | 196.36 ns |
| Publish and draw eight times | 1,034.72 ns | 219.32 ns |

These are median batch times for cue iteration without Canvas rendering. On the first call after decoding the saved bank in 20 fresh processes per path, the median rose from 2.25 to 5.56 µs. The worst rose from 3.50 to 9.71 µs.

## Rendering and cue state

Three focused checks passed. They covered slot order, cue edits, track replacement, empty banks and clamping. The overview renders matched exactly at 1×, 2× and 3× in explicit sRGB bitmaps. The default SwiftUI image output differed at 2× in the first trial. The existing scrolling-overlay test reproduced the same two failures on the unchanged R1302 binary.

## Paired Release replay

Each pair used the private 64-minute mix, the four-second peer loop, 448 catalogue steps and a refresh during loading. Each source condition ran twice with opposite build order. Every process made one first load and three repeats. The first cue was due at 84 ms with an immediate source and at 140 ms with a 100 ms source wait.

| Worst time | Original sort on draw | Order at publication |
| --- | ---: | ---: |
| Immediate source, first cue | 13.21 ms | 19.22 ms |
| Immediate source, repeat cue | 4.49 ms | 5.45 ms |
| Immediate source, first queue gap ending after commit | 20.28 ms | 20.68 ms |
| Immediate source, repeat queue gap ending after commit | 11.71 ms | 13.44 ms |
| Held source, first cue | 2.09 ms | 3.69 ms |
| Held source, repeat cue | 3.37 ms | 8.95 ms |
| Held source, first queue gap ending after commit | 20.70 ms | 22.96 ms |
| Held source, repeat queue gap ending after commit | 10.99 ms | 18.48 ms |

The slowest trial cue fell due 18.60 ms after commit. Its paired control fell due 25.39 ms after commit. Both handlers started about 30 ms after commit. The 6.80 ms difference in the deadlines limits the comparison between those responses. All repeat cue responses met 16.67 ms.

Keep the current renderer. Preparing the ordered bank added first-call work. The Release replay showed no consistent reduction in the queue gaps after commit. Use deadlines at the same interval after commit to compare changes in that window.

## Verification scope

All 32 loads kept the source file opening, four-second peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The repository check found the same ten broken links in the historical Traktor notes.

The Mac used an offscreen window and simulated input. The reported freeze and eight-hour A10X acceptance remain open.

`TestBuilds/r1303` holds the trial patch, build and fixture digests, benchmark inputs and output, replay settings and logs.
