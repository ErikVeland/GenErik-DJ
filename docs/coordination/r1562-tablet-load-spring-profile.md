# R1562 · Profile tablet loads with the Load spring enabled

The iPad Load knob uses a spring on release when Reduce Motion is off. Recent Mac replays used the spring only when the replay settings explicitly enabled it. The Mac replay now enables the spring when `TDJ_MIX_REPLAY_TABLET=1`. Set `TDJ_MIX_REPLAY_LOADER_SPRING=0` to run a control on the same executable.

Seven focused Mac Release tests passed across 19 cases. They cover Load contact ownership, protected targets and browser dismissal. The changed view also passed the iOS SDK parse check.

## Profile on the incoming main

The Mac Release executable matches application and replay source at `aada0f39`. It explicitly enables the tablet spring. Each run walks 448 catalogue steps, opens the same 208-entry playlist and selects the authorised R1235 mix through its song row. The mounted Load slider loads the mix once and repeats the load three times. Music holds its reply for 100 ms. The peer plays a four-second loop throughout.

Each cell gives the first load and the worst repeat in milliseconds. Cue timing starts when the cue is due. Layout and waveform timing start at selection.

| Browser and order | First host layout | First changed headphone buffer | Full waveform |
| --- | ---: | ---: | ---: |
| Partly open, first | 22.86 / 25.32 | 42.36 / 46.66 | 132.10 / 114.56 |
| Expanded, second | 10.71 / 19.93 | 20.54 / 43.26 | 133.51 / 117.46 |
| Expanded, first | 12.83 / 18.71 | 26.75 / 36.28 | 119.50 / 114.86 |
| Partly open, second | 14.61 / 24.57 | 36.21 / 49.75 | 119.96 / 114.24 |

All 16 cues changed the headphone signal before Music replied. All exceeded 16.67 ms. The peer matched 4,286,464 stereo frames with zero stream faults. Each load restored the exact mix, 388,443 waveform bins, 168 sections and eight cues.

The host recorded 6,538 layout calls over the measured loads. Only 32 finished before their cue handlers. The archived [R1559 comparison](r1559-clipped-loader-return.md) also recorded exactly two layout calls before the handler on each load. The rest fell from 8,285 with the original return to 774 with the hidden return suppressed. The early cue still waits through deck layout and display commit.

## Where the early cue waits

SwiftUI graph work appeared in 1,518 of 1,633 running main-thread samples before the first host layout from the partly open browser. It appeared in 1,087 of 1,148 samples from the expanded browser. Raster resize appeared in 53 samples from the partly open browser and eight from the expanded browser. After the first layout, all 619 partly open and 489 expanded samples before cue entry included a Core Animation commit.

On the slowest partly open cue, main thread 259 mounted the pending deck at 19.83 ms. The cue handler started at 40.66 ms. The headphone buffer changed 49.75 ms after the cue fell due. The Music worker on thread 4867 resolved the source at 102.97 ms. The saved waveform mounted at 114.24 ms, the transport asset became ready at 120.96 ms and transport committed at 132.44 ms. These times start at selection unless stated otherwise.

## Consecutive loads on the same executable

The revised replay loaded the same mix 48 times from the partly open browser. It ran a second 48-load process with the spring explicitly off. Both processes used the 100 ms Music hold and the same cue and audio buffer settings. The first process confirmed the spring was on without an override. The second confirmed the override turned the spring off.

| Measure | Spring on | Spring off |
| --- | ---: | ---: |
| Host layout calls before cue entry | 96 | 96 |
| Host layout calls after cue entry | 27,810 | 2,269 |
| Median repeat host layout CPU after cue entry | 112.02 ms | 17.29 ms |
| First changed headphone buffer | 46.33 ms | 41.22 ms |
| Slowest repeat changed headphone buffer | 58.33 ms | 56.96 ms |
| Slowest repeat to the cue output threshold | 58.33 ms | 117.44 ms |
| Longest repeat display gap through transport commit | 58.38 ms | 56.60 ms |
| First full waveform | 121.71 ms | 117.10 ms |
| Slowest repeat full waveform | 121.38 ms | 123.45 ms |

The first changed buffer missed 16.67 ms in all 96 loads. The peer matched 7,353,856 stereo frames with zero stream faults. Every load restored all 388,443 bins, 168 sections and eight cues. The processes ran for 77 and 78 seconds. Their final resident memory samples were 463 and 464 MiB. The Mac process memory includes the replay harness and saved catalogue.

Keep the realistic spring default in the replay. The extra host layout work follows cue entry in this workload. A separate investigation still needs to reduce the graph and layer work before the cue handler. Neither process reproduced the reported 13-second freeze. Physical A10X response and the eight-hour set remain open.

`TestBuilds/r1562` retains the executable digests, source patches, replay settings, traces, raw logs and measurement scripts.
