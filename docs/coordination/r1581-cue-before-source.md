# R1581 · Locate the cue wait after browser close

The mounted Mac replay uses application and test source from `1fd60660`. The same executable loads the authorised 64-minute R1235 mix from the partly open and expanded browsers in both orders. The browser walks 448 catalogue steps and opens the same 208-entry playlist. The peer runs its four-second loop. Music holds each reply for 100 ms.

The cue falls due 4 ms after Load release. The replay uses 512-frame software audio blocks and keeps the 16.67 ms response limit. Time Profiler samples the main thread. The stack counts exclude 0.5 ms at each interval boundary.

| Browser and order | Cue handler, first / slowest repeat | Changed headphone buffer, first / slowest repeat |
| --- | ---: | ---: |
| Partly open, first | 35.32 / 46.13 ms | 49.08 / 59.67 ms |
| Expanded, second | 24.24 / 21.41 ms | 29.93 / 33.36 ms |
| Expanded, first | 14.00 / 34.08 ms | 17.85 / 46.47 ms |
| Partly open, second | 34.06 / 39.21 ms | 43.77 / 46.99 ms |

The browser close returned in 0.038 to 0.126 ms across the 16 loads. After it returned, the partly open browser took 12.47 to 25.88 ms to reach first host layout. The expanded browser took 8.09 to 17.89 ms. The changed headphone buffers preceded the Music replies by at least 40.99 ms. Every buffer exceeded the response limit.

## Main-thread stacks

| Sample interval | Partly open, four loads | Expanded, eight loads |
| --- | ---: | ---: |
| Close return to first layout, SwiftUI graph updates | 774 / 805 | 934 / 951 |
| Close return to first layout, observation cancellation | 10 / 805 | 11 / 951 |
| Layout return to cue handler, Core Animation commit | 307 / 307 | 474 / 474 |
| Layout return to cue handler, gradient paint | 41 / 307 | 0 / 474 |

No saved sample in either interval contains the observation set-copy stack from the [A10X watchdog](r1110-a10x-stalls.md). The Mac delay after the synchronous close is mainly SwiftUI graph work before layout and layer commits after it. The known dock paint cost affects the later interval. The graph stacks still leave most of the earlier interval without a specific view to change. [Dock paint probe](r1551-dock-paint-probe.md)

## Verification

All 16 loads restored 388,443 saved waveform bins, 168 sections and eight cues. The peer matched 4,277,248 stereo frames with zero stream faults. Instruments left the last trace unfinished after its replay passed. The timing table includes that replay. The stack table uses the three saved traces.

`TestBuilds/r1581` holds the replay settings, stack analysis, traces and raw logs. The original freeze and physical A10X response still need an on-device trace and acceptance. The eight-hour set remains open.
