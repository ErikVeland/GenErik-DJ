# R1164 · Cue timing and partial waveform drawing

## When the cue reached SwiftUI

The [highlighted library replay](r1162-library-detail.md) requested a headphone cue 4 ms after each selection. The other deck played a four-second loop. A private Mac test added timestamps to the window, main queue, cue handler, source handoff and waveform drawing. Both runs used the tablet panel policy.

| Interval in ms, median / worst | Original, 24 loads | Shorter paths, 24 loads |
| --- | ---: | ---: |
| First layout | 16.11 / 18.27 | 16.29 / 19.25 |
| Layout return to cue handler | 4.89 / 5.67 | 5.26 / 5.73 |
| Cue handler | 0.24 / 0.40 | 0.24 / 0.52 |
| Handler return to SwiftUI | 7.00 / 7.75 | 7.12 / 8.40 |
| Scheduled cue to SwiftUI | 24.58 / 28.17 | 25.39 / 29.96 |

The test queued an immediate callback before layout. The callback ran after layout, within 0.012 ms of the cue handler. Each time, the handler finished before the main thread adopted the source opening. SwiftUI then reported the change. A populated waveform first drew at least 0.52 ms later. An empty overview during layout took at most 0.03 ms.

The populated drawings cannot explain the earlier cue delay in these runs. The time between layout and the first callback needs a separate check. The offscreen window measures neither physical touch nor display presentation.

## Reduce work on later frames

The 64-minute mix initially had 50 waveform bins. The overview still checked every pixel and filled three arrays across the whole view. It now stops at the end of the decoded bins. Each layer retains one baseline point after the last pixel. A lookup for a single bin can read that bin directly. The app prepares the frequency bands as before.

Both runs drew the populated overview 52 times. The median draw took 0.51 ms before the change and 0.03 ms after it. The median main waveform draw for the same 50 bins fell from 0.71 to 0.60 ms.

A separate optimised Mac test compared the three paths at 840 combinations of size, position and data length. All paths matched. The overview test used 50 bins and 2,224 pixels. The paths took about 8 microseconds before the change and 1 microsecond after it. These figures cover only the work to build the paths.

## Regular Mac run

All 18 focused checks passed with the probes removed. Each of the 24 deck images matched both earlier reference sets byte for byte. The test covered the fallback and band drawings.

Both regular runs used two Music entries for the 64-minute mix, 6,036 saved tracks and 7,210 Music entries. Each run included two new registrations and 118 repeats. The Mac replay used the same tablet panel policy and 1,112 by 774 window.

| Time in ms, median / worst | R1162 | R1164 |
| --- | ---: | ---: |
| First layout | 16.54 / 20.18 | 16.32 / 21.71 |
| Pending view mount | 12 / 15 | 12 / 16 |
| Opening returned to main thread | 22 / 27 | 22 / 27 |
| Scheduled cue to handler | 18.32 / 23.25 | 17.93 / 23.49 |
| Scheduled cue to SwiftUI | 25.72 / 33.29 | 25.21 / 31.63 |

| Time in ms, median / worst | R1162 | R1164 |
| --- | ---: | ---: |
| Main queue interval through commit | 22.55 / 27.43 | 22.12 / 27.70 |
| Interval ending after commit | 10.12 / 16.48 | 10.01 / 13.62 |
| First transport commit | 73.90 / 76.00 | 70.20 / 72.32 |
| Repeat transport commit | 48.51 / 56.88 | 48.34 / 54.88 |

All 120 cues reached SwiftUI before commit. All openings matched. The loop on the other deck retained its generation and playback state. The offline renderer reported no missing frames, read misses or I/O errors. The stream buffers returned to zero.

The slowest cue improved in the regular run and took longer in the instrumented run. The shorter paths reduced drawing time. The results do not establish a reduction in the earlier cue delay. In 118 of 120 regular loads the longest interval still started at selection.

Next, separate the first layout from the work that follows it before the main queue serves a callback. After the hold, check both A10X displays, physical input, first playable audio and audible continuity.

## Private evidence

The runs used `d31059af` with the recorded patches in `TestBuilds/r1164`. See `trace.patch`, `measure.patch`, `phases.txt`, `phasesTrim.txt`, `event-order.txt`, `instrumented.txt`, `benchmark.swift` and `bench.log`. The regular run used `regular.patch`. See `regular.log`, `images.log`, `tabletCueDetailRegular120.log` and `compare.log`.
