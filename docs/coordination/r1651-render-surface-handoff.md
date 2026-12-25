# R1651 · Trace render waits during playlist Load

[R1650](r1650-playlist-picker-rows.md) found delays between the prepared source and the next load request. This check uses the current app source at `957ad3c4` and the unchanged R1649 Mac Release replay.

Each capture walks 448 catalogue steps in the 103,277-row fixture and opens the saved 208-row playlist. The expanded browser uses the mounted Load slider to select the 64-minute R1235 mix 12 times. The other deck plays its four-second loop. Music holds the reply for 100 ms. The software audio uses 512-frame blocks and keeps the 16.67 ms Cue limit.

## Two waits during Load

The high-frequency Time Profiler capture found a 10.71 ms wait from worker resume to main-actor receipt. That interval contained zero running main-thread samples. A separate repeat took 11.29 ms between opening return and the load request. All six running samples in that interval contained a Core Animation commit. One stack showed RenderBox waiting for an image queue. The last showed Metal command submission.

Thread Activity measured the main thread directly in a second capture. In the slowest repeat it spent 9.88 ms of a 10.36 ms source handoff in matched RenderBox surface waits. The table uses exact stage timestamps and trims 0.20 ms at each end. The blocked stack timestamps matched the scheduler events.

| Load ordinal | Worker resume to main receipt | Matched render-surface waits in the interval |
| --- | --- | --- |
| 2 | 4.34 ms | 2.70 ms |
| 5 | 10.36 ms | 9.88 ms |
| 10 | 2.29 ms | 1.79 ms |

The opening-to-request interval reached 1.35 ms in the Thread Activity capture. The longest early Cue handler wait was 33.06 ms. The main thread ran for 32.35 ms in the trimmed interval. Across all 12 early Cue waits it ran for 89.18–99.16% of the measured time.

In the existing [192-load replay](r1647-sustained-mounted-playlist.md) with immediate replies, the repeat median wait from worker resume to main receipt was 39.09 ms. The longest took 51.37 ms. After opening returned, the repeat median to the load request was 4.04 ms and the longest took 10.30 ms. The immediate replay moves source availability into the earlier browser and deck update.

The 24 profiled loads restored all 388,443 bins, 168 sections and eight cues. The peer matched 3,511,808 stereo frames with zero stream faults. All 576 checked headphone buffers matched after the fade. All 24 changed Cue buffers missed 16.67 ms. The high-frequency capture recorded a 20.73 ms software render interval. The Thread Activity capture recorded 13.30 ms.

## Where the slow layer draws

A test-only probe recorded RenderBox layer displays of at least 1 ms during another 12 mounted loads. It records elapsed time and the layer's bounds and path in the 1,112 by 774 point Mac host. It uses the same app source and restores the original display method after the replay.

The probe found 38 slow displays. Of these, 33 came from a SwiftUI drawing layer at y=465 points with a height of 259 points. This matches the playing deck's detail waveform area. The layer moved horizontally during playback. Its width ranged from 738 to 1,328 points. It appeared on 10 loads and took up to 10.59 ms per call.

The final load spent 4.04 ms waiting for the main actor after the worker resumed. A display call in that area overlapped 3.90 ms of the wait. These 33 calls had zero overlap with the early Cue handler waits in this replay. [R1652](r1652-peer-waveform-paint.md) subsequently identified the loop Canvas as the source of these draws.

The owner replay matched another 1,771,520 peer stereo frames and 283 checked headphone buffers after the fade. It restored the saved preparation on every load. All 12 changed Cue buffers missed the deadline. Two focused timing tests passed.

## Earlier checks that still apply

[R1532](r1532-opening-scheduler-trace.md) recorded the same render wait during a partly open Load. [R1533](r1533-renderer-surface-waits.md) found the stack with both waveform renderers. [R1553](r1553-ready-waveform-handoff.md) found that skipping the control yield widened the early display gap in every pair.

[R1450](r1450-scrolling-loop-overlay.md) tried replacing the loop Canvas with a shape. Six of 28 exact pixel comparisons failed. The first display gap grew in three of four replay pairs. [R1522](r1522-waveform-beat-row.md) moved beat marks onto an image row and delayed the immediate first layout and waveform. [R1652](r1652-peer-waveform-paint.md) isolates the loop paint and retains the existing overlay in the app.

`TestBuilds/r1651` holds the exact executable digests, test-only probe patch, traces, matched stacks and geometry. This uses an offscreen AppKit host. The reported freeze, physical A10X response and the eight-hour set remain open.
