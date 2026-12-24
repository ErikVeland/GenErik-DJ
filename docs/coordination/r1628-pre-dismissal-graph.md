# R1628 · Trace the graph update before browser close

The [R1627 comparison](r1627-mounted-playlist-list-comparison.md) found a second host layout on the native playlist path. The first Cue still arrived late with either list. This check uses Time Profiler and the same Mac Release executable to separate the work during Load release from the work after browser close.

Each run selects the same mounted playlist row and loads the authorised 64-minute R1235 mix four times from the expanded browser. The peer deck plays the four-second loop. Music holds its reply for 100 ms. The trace aligns running main-thread samples with the exact selection, dismissal, pending mount, first layout and Cue markers. It trims 0.3 ms from both ends of each sample window.

## Which write triggers the update

Both renderers run SwiftUI graph work inside the deck's preparing notification, before the browser starts to close. The sampled call starts at `preparingNativeMusic.insert(deck)` in `beginNativeMusicLoad`. It calls `updatePreparingDecks`, which writes the deck's Boolean observation slot. SwiftUI reaches `GraphHost.flushTransactions` through the slot's `willSet` callback.

The call addresses resolve to the same source lines in both processes. The stacks contain queued SwiftUI state work, including evaluation of the Load slider. The separate waveform preview publication happens after the browser close.

| Expanded list | Selection to dismissal start | Close return to first layout | Preparing notification stacks before close | Graph stacks from close return to first layout | Layouts before Cue |
| --- | ---: | ---: | ---: | ---: | ---: |
| Native | 0.99–2.95 ms | 7.28–19.41 ms | 39 / 39 | 414 / 424 | 2 on each load |
| SwiftUI | 2.30–6.27 ms | 8.94–16.46 ms | 132 / 132 | 502 / 515 | 1 on each load |
| Native with Load spring off | 1.68–2.23 ms | 11.29–17.98 ms | 53 / 53 | 573 / 592 | 2 on each load |

Dismissal itself takes 0.04–0.10 ms. Most of the sampled graph work after it returns occurs before the pending deck mounts. With the spring on, the native table appears in 45 samples after the first layout and before Cue. All 169 native samples in that interval are within Core Animation commit.

The spring-off check uses the replay's existing switch. SwiftUI still flushes transactions in the same preparing notification on all four loads. Keep the Load spring. A change to this stage needs to reduce the synchronous graph work before dismissal while preserving the load protection and the pending deck.

## Replay checks

Across all 12 loads, the playing deck matched all 3,174,912 stereo frames with zero stream faults. Each load restored 388,443 waveform bins, 168 sections and eight cues. All 292 checked headphone buffers matched after the fade. The first changed buffers took 17.04–43.28 ms across the three runs, above the 16.67 ms limit.

The instrumented replay records when the callback and buffer complete. Physical A10X response, the reported freeze and the eight-hour set remain open. `TestBuilds/r1628` holds the trace settings, symbol checks, sample windows and raw results.
