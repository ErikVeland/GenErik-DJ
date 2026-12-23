# R1509 · Measure catalogue layout and browser dismissal separately

[R1483](r1483-performance-dock-resize-isolation.md) found scroll sizing during browser resize even with the performance dock removed. This comparison tests the native song table and the SwiftUI song list on the current application source. The iPad app selects the native table in its build configuration.

Both modes use one Mac Release executable. Its application and test source matches `39459717`. Only the catalogue switch changes within a pair. Both modes take the same 448 scroll steps and return to the top before opening the same 208-entry playlist. The browser starts at 346 points. The mounted Load slider selects the private R1235 mix once and repeats the load three times. The peer deck plays its four-second loop.

The mounted headphone cue falls due 4 ms after selection. The replay keeps the 512-frame audio block and 16.67 ms cue limit. Both modes run in each order with immediate Music replies and with a 100 ms hold.

## Timed replay

Both lists reached the same scroll offset and returned to zero. The native table reported 418,064 points of content. The SwiftUI list reported an estimated 370,352 points.

Times are in milliseconds. The catalogue column gives the worst display gap during scrolling and the longest scroll layout call. Positioning measures the move to the partly open browser before selection. The last three columns give the first load and the slowest repeat for each measure. The load display gap covers selection through transport commit.

| Run order and list | Catalogue gap / layout | Worst positioning | Headphone cue | Load display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: | ---: |
| Held A, native | 28.15 / 18.46 | 29.05 | 35.13 / 41.51 | 30.78 / 38.01 | 117.89 / 112.58 |
| Held A, SwiftUI | 32.91 / 21.12 | 30.23 | 31.71 / 41.87 | 25.24 / 40.62 | 119.83 / 121.01 |
| Held B, SwiftUI | 32.60 / 22.02 | 31.99 | 36.39 / 44.99 | 40.32 / 45.82 | 118.21 / 114.97 |
| Held B, native | 27.79 / 17.95 | 30.68 | 24.62 / 35.70 | 30.07 / 35.98 | 117.79 / 120.62 |
| Immediate A, SwiftUI | 33.13 / 21.64 | 30.13 | 35.31 / 47.04 | 36.59 / 39.48 | 76.66 / 59.30 |
| Immediate A, native | 31.02 / 18.87 | 36.09 | 47.97 / 50.09 | 44.02 / 51.50 | 78.60 / 64.65 |
| Immediate B, native | 26.83 / 18.52 | 36.00 | 45.05 / 53.06 | 40.66 / 43.92 | 81.95 / 61.04 |
| Immediate B, SwiftUI | 32.74 / 20.94 | 32.66 | 50.43 / 47.50 | 43.71 / 52.06 | 86.34 / 62.85 |

The native table shortened the worst scrolling display gap by 2.11 to 5.91 ms in all four pairs. It recorded 1,232 to 1,243 display intervals during the catalogue walk. The SwiftUI list recorded 956 to 977. The native table also shortened the longest scroll layout in each pair.

The native table brought the slowest repeat cue forward in both held pairs. It delayed that cue by 3.05 and 5.56 ms in the immediate pairs. All 32 cues exceeded 16.67 ms. The source request started on a worker within 3 ms of selection in every run.

All 32 loads reopened the exact mix with 388,443 waveform bins, 168 sections and eight cues. The playing deck matched all 8,484,352 stereo frames with zero stream faults.

The focused browser ownership test passed. It verifies that a load can close only the browser opening that it owns.

## Main-thread profile

Time Profiler captured four more held-reply loads per list. The table counts matching stacks among running main-thread samples. The windows omit 0.5 ms at each boundary. The traces use separate runs from the timing pairs.

| Window and stack | Native table | SwiftUI list |
| --- | ---: | ---: |
| Selection to first host layout, SwiftUI graph updates | 807 / 862 | 980 / 1,049 |
| Selection to first host layout, scroll view | 11 / 862 | 17 / 1,049 |
| Selection to first host layout, native table or song row | 0 / 862 | 0 / 1,049 |
| First host layout return to cue handler, Core Animation commit | 157 / 157 | 162 / 162 |
| Source return to full waveform mount, SwiftUI graph updates | 380 / 441 | 378 / 414 |

Both paths spent about 93% of their running samples in SwiftUI graph updates before the first host layout. Every running sample between layout return and the cue handler included a Core Animation commit. The eight profiled loads matched another 2,136,064 stereo frames.

## Decision

Keep the native table for catalogue scrolling. The next dismissal investigation should focus on the graph updates and layer commits that both lists share. The early cue deadline, reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1509` holds the executable reference, replay settings, logs and traces. The scoped executable includes the browser ownership test. The separate native table unit test needs a build that includes its source file.
