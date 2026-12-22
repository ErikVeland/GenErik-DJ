# R1387 Queue transport before the deck update

[R1381](r1381-deck-request-cue.md) sampled SwiftUI and Core Animation between the deck request and the transport request. The transport task joins the main actor queue after the deck publishes its load state. This trial queues that task before the deck update.

The load still publishes the prepared track, viewport and waveform state in one synchronous call. The transport task reads that state when the main actor runs it. It waits for the previous transport task and checks the load token before it starts playback work.

Eleven focused Mac tests passed across 18 cases. They cover queued Play, cancellation, recall, cloning, Freeze on load, the waveform handoff and peer playback. The iOS SDK parsed the changed file.

## Private mix replay

The private R1235 replay compares the Release build from `79129e05` with the trial. Each process walks 448 catalogue steps, then runs one first load and three repeats. The browser starts closed or partly open. Both builds run first in each position. The four-second peer loop plays throughout.

The replay schedules a headphone cue 4 ms after selection or 5 ms after the deck request. It keeps the 16.67 ms response limit and 512-frame software buffers.

Each cell gives the control followed by the trial. The transport and commit columns show the worst first load of the two run orders.

| Browser and cue schedule | Deck request to transport request | Selection to commit | Late cues |
| --- | ---: | ---: | ---: |
| Closed, 4 ms after selection | 30.06 → 26.75 ms | 90.68 → 84.18 ms | 8/8 → 8/8 |
| Partly open, 4 ms after selection | 21.56 → 19.73 ms | 92.81 → 90.06 ms | 8/8 → 8/8 |
| Closed, 5 ms after deck request | 28.85 → 29.42 ms | 88.18 → 85.80 ms | 6/8 → 3/8 |
| Partly open, 5 ms after deck request | 21.20 → 21.34 ms | 95.82 → 93.51 ms | 2/8 → 3/8 |

The early cue fell due before the deck request on all 32 loads. The worst repeat headphone wait rose from 27.81 to 33.36 ms with the browser closed. With the browser partly open, it rose from 43.55 to 48.28 ms.

All 32 deck-request cues fell due between the deck and transport requests. With the browser closed, the worst repeat wait between those requests rose from 18.41 to 19.01 ms. With the browser partly open, it fell from 13.78 to 13.50 ms.

All 64 loads kept the exact source opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 15,332,864 stereo frames. The stream recorded zero read misses, missing frames and I/O errors.

## Main-thread trace

Separate Time Profiler runs used the partly open browser and the cue due 5 ms after the deck request. The main thread ID was 7059773 for the control and 7064248 for the trial. The first deck-to-transport wait was 21.90 ms on the control and 21.81 ms on the trial.

Between those requests, SwiftUI graph work or Core Animation layer work appeared in 52 of 52 control samples. It appeared in 55 of 56 trial samples. These counts exclude 0.5 ms at each interval boundary. The task still waits while the main thread updates the view graph and commits layers.

All eight profiled loads matched the waveform and peer loop. The loop matched another 1,924,608 stereo frames. The first trial trace lacked the test resources. The repeat used the complete test bundle.

## Decision

Set aside the earlier queue order. Three fewer closed deck-request cues missed the limit. One more partly open cue missed. Both early repeat maxima grew. The profiled first load still spent about 22 ms between the requests. The reported freeze, physical A10X response and sustained set remain open.

`TestBuilds/r1387` holds the trial patch, executable digests, replay logs and Time Profiler traces, including the initial failed capture.
