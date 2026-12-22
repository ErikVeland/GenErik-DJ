# R1395 Locate the selection work around host layout

The first callback with the browser partly open varied by up to 11.80 ms between the [R1394](r1394-pending-adaptive-grid.md) baseline runs. The test executable, settings and starting deck geometry matched. The first full waveform varied by up to 12.50 ms. The Music source reply arrived within 0.50 ms in each partly open baseline. These repeats show how much timing can move without a source change.

## Same-executable layout comparison

The Mac ran both layout modes on the archived R1394 baseline executable. Each process walked 448 catalogue steps, loaded the private R1235 mix once and repeated the load three times. The playing deck kept its four-second loop. Each layout mode ran first once with the browser partly open and once with it closed.

The scheduled replay lets AppKit lay out the window on the next available update. The forced replay calls `layoutSubtreeIfNeeded()` after selection. Both use the immediate Music reply, a cue due 4 ms after selection and 512-frame software buffers. The diagnostic records the end of the forced call and keeps the 16.67 ms cue limit.

The table gives the worst first load and worst repeat from the two run orders.

| Browser and host layout mode | First callback | Repeat callback | First host layout CPU | First cue buffer | Repeat cue buffer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Closed, scheduled | 26.74 ms | 26.89 ms | 4.13 ms | 24.77 ms | 31.55 ms |
| Closed, forced | 27.01 ms | 27.92 ms | 24.04 ms | 23.00 ms | 33.67 ms |
| Partly open, scheduled | 41.48 ms | 45.24 ms | 5.51 ms | 41.82 ms | 50.57 ms |
| Partly open, forced | 37.31 ms | 41.30 ms | 29.76 ms | 36.68 ms | 41.80 ms |

The pending deck mounted before the forced call returned on all 16 forced loads. With the browser partly open, the forced call used another 23.70 to 24.25 ms of CPU on the first load. Main-thread CPU to the first callback decreased by 1.12 to 4.22 ms. The larger change in the host layout counter reflects where AppKit and SwiftUI run the work.

The first callback still waited 5.56 to 7.15 ms after the forced call returned with the browser partly open. With the browser closed that wait was 2.31 to 2.33 ms.

All 32 headphone cues exceeded 16.67 ms. All 32 loads kept the exact source, 388,443 waveform bins, 168 sections and eight cues. The playing loop matched 7,664,640 stereo frames. The stream reported zero read misses, missing frames and I/O errors.

## Samples around the measured layout call

The archived [R1389](r1389-handoff-profile.md) Time Profiler traces use scheduled layout. Split each of their eight selection intervals at the recorded start and end of the first host layout call. Omit 0.50 ms at each boundary. Before that call, 161 of 163 running main-thread samples included a SwiftUI graph flush. All 28 samples after that call and before the first callback included a Core Animation commit.

In the first partly open trace, the call used 4.41 ms of CPU. The interval before it lasted 25.46 ms. The interval after it lasted 5.86 ms. In the closed trace, the corresponding times were 3.45 ms of CPU, 22.10 ms before and 1.54 ms after. The trace main-thread IDs were 7115564 and 7112749.

## Decision

Keep the scheduled layout. Follow the SwiftUI graph before the host call and the layer commit after it when testing the partly open resize. Retain selection-to-callback and cue timing as the comparison measures. The reported freeze and physical A10X response remain open.

`TestBuilds/r1395` holds the executable and fixture digests, run settings, timing logs and the archived trace analysis.
