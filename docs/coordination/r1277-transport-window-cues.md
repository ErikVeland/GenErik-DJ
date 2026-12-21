# R1277 · Replay cue response around transport commit

The last Mac replay recorded a 22.37 ms queue gap after a first transport commit. Its simulated cue was due about 4 ms after selection. [R1276](r1276-retained-detail-metadata.md)

Earlier Mac profiles found view graph or layer work in six first-load gaps after commit. [R1255](r1255-cold-handoff-profile.md)

The Mac replay now accepts `TDJ_MIX_REPLAY_CUE=commitWindow`. It schedules the cue before selection so a busy main queue cannot move the deadline. It records the actual deadline, handler and SwiftUI response relative to transport commit. The earlier cue modes keep their timing checks.

| Source reply | First load deadline | Repeat deadlines |
| --- | ---: | --- |
| Immediate | 64 ms | 48, 56, 64 and 72 ms |
| Held for 100 ms | 156 ms | 132, 140, 148 and 156 ms |

The times are relative to selection. The first load in each process can reuse the Mac file cache. The replay used the private 64-minute mix and the four-second peer loop. Both cue schedules used the same binary, fixture and browser start state within each pair. Each schedule ran first once per source and browser state.

## Mac results

| Source and cue schedule | First cues over 16.67 ms | Worst first | Repeat cues over 16.67 ms | Worst repeat |
| --- | ---: | ---: | ---: | ---: |
| Held, 4 ms | 0/4 | 12.05 ms | 14/32 | 21.49 ms |
| Held, near commit | 2/4 | 25.26 ms | 0/32 | 11.70 ms |
| Immediate, 4 ms | 1/4 | 17.22 ms | 1/32 | 18.14 ms |
| Immediate, near commit | 2/4 | 21.63 ms | 0/32 | 4.65 ms |

In the commit window, 71 of 72 deadlines fell after transport committed. The four late responses all came from first loads with the browser expanded. The expanded replay highlighted a song and invoked the detail load command directly. The closed replay used the direct Music load command.

The slowest cue was due at 155.95 ms, after transport committed at 141.20 ms. The handler waited 16.46 ms. SwiftUI reported the cue after 25.26 ms. A separate closed first load had a 28.67 ms timer interval after commit. Its cue took 8.25 ms.

All 144 timed loads kept the peer loop, full waveform, 168 sections and eight saved cues. The offline renderer reported zero read misses, missing frames and I/O errors. Five focused replay tests and four smoke loads passed.

## Main thread samples

Four separate Instruments captures covered one first load and three repeats each. Temporary test markers matched the cue deadlines and callback intervals to the sampled main thread. Instruments recorded SwiftUI graph flushes or Core Animation commits in 68 of 69 running samples. Those samples came from the four longest first-load intervals after commit.

An immediate-source first load with the browser closed took 21.56 ms to report its cue. The deadline fell 16.46 ms after commit. The handler waited 13.76 ms. SwiftUI graph or Core Animation work appeared in all 12 running samples during that wait. After the handler began, five of the six samples before the cue report showed a graph flush.

The Instruments runs serve as diagnostics. The Mac replay uses simulated input, an offscreen window and offline audio. The reported 13-second freeze and eight-hour A10X acceptance remain open. The iPad hold continues.

`TestBuilds/r1277` holds the replay patch, fixture and binary digests, and timing logs. Its `trace` folder holds the temporary markers, captures, stack exports and timing alignment. The first compile failed on the new timing branch. The corrected branch passed all checks.
