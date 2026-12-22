# R1370 Measure the two pending deck updates

[R1364](r1364-selection-cue-deadlines.md) found a cue wait between the deck load request and the transport request. In the current path, the header leaves its pending state when the app queues the deck load. The waveform leaves that state when the transport task starts. Each change can start a view update.

## Current Mac capture

Four Time Profiler runs used R1369, the private 64-minute mix and a four-second peer loop. The browser either dismissed at selection or started closed. The provider replied immediately or after a 100 ms hold. Each run made one first load and three repeats with a cue due 4 ms after selection.

| First load | Provider request (ms) | Pending view (ms) | First callback (ms) | First headphone buffer (ms) |
| --- | ---: | ---: | ---: | ---: |
| Closed, held | 0.22 | 16.65 | 23.10 | 26.03 |
| Dismissal, held | 0.24 | 18.05 | 25.17 | 28.94 |
| Closed, immediate | 0.31 | 18.23 | 25.66 | 29.05 |
| Dismissal, immediate | 0.33 | 17.00 | 24.17 | 21.29 |

Provider, view and callback times start at selection. Headphone times start at the cue deadline. The four first callbacks used 23.02 to 25.62 ms of main-thread CPU. The loader had already requested the source in each run.

Across all 16 loads, all 213 running samples before the pending view mounted included a graph flush. After mount, 117 of 134 samples included a Core Animation commit and 74 included host layout. One sample included waveform drawing. These categories can overlap.

The software master matched 3,814,400 peer frames. All loads kept the exact opening, waveform, sections and cues. Fourteen headphone cues exceeded 16.67 ms.

## Handoff trial

The trial keeps the header and waveform pending together until the transport task starts. The already queued Play intent still belongs to the current selection. The task checks ownership before it clears the preview. Recall and prepared-file loads keep their existing handoff.

Ten focused Mac tests passed across 13 cases. They covered queued Play, cancellation, a replacement selection, recall and the playing peer deck. The iOS SDK parsed the two changed Swift files.

## Paired replay

The direct Release runs used immediate Music replies and the same catalogue walk, source and 512-frame software buffers. Each process loaded the mix once and repeated the load three times. Each cue fell due 4, 20 or 36 ms after selection. The 36 ms runs put more cue deadlines inside the deck-to-transport interval.

The first handoff took less time in all four pairs with a cue at 4 or 20 ms. Late cues fell from eight to seven across 16 loads per version. At 36 ms the shorter handoff moved the cue into a later interval on some loads.

| 36 ms cue deadline | R1369 | Combined update |
| --- | ---: | ---: |
| First handoff with browser closed, first pair | 29.20 ms | 22.30 ms |
| First handoff with browser closed, reversed order | 29.59 ms | 22.18 ms |
| Late first cues | 3 of 4 | 3 of 4 |
| Late repeat cues | 0 of 12 | 7 of 12 |
| Repeat cues due after transport request that also missed 16.67 ms | 0 | 6 |
| Worst repeat cue | 15.88 ms | 31.15 ms |

In one closed-browser repeat, the handoff shortened from 18.61 to 8.49 ms. The changed headphone buffer took 31.15 ms, up from 15.88 ms. Across the closed-browser repeats at 36 ms, R1369 took 19.97 to 24.62 ms from transport request to commit. The trial took 29.42 to 37.32 ms. Set aside the trial. Check the interval through transport commit.

All 64 direct loads preserved the source opening, 388,443 waveform bins, 168 sections and eight cues. The software master matched 15,238,144 peer frames. The streaming counters recorded zero read misses, missing frames and I/O errors. Four focused Mac checks passed after restoring the existing handoff.

The Mac used a hosted window and software audio buffers. The reported freeze, physical A10X response and eight-hour acceptance remain open. The captures, source patch, binary digests and run settings are in `TestBuilds/r1370`.
