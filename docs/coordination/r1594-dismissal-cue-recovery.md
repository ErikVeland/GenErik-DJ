# R1594 · Measure cue recovery after browser dismissal

[R1581](r1581-cue-before-source.md) found that a cue due 4 ms after Load release waited through SwiftUI and Core Animation work. This check measures how long that delay persists on the current replay and where it spends the 16.67 ms response budget.

The Mac Release executable uses `c3122ca5`. Each process walks the same 448 catalogue steps, opens the 208-entry Music playlist and selects the authorised 64-minute R1235 mix with the browser partly open. The other deck plays its four-second loop. Music holds the source reply for 100 ms.

The replay calls the mounted headphone button at a fixed offset after Load release. Each offset uses one first load and three repeats in each of two fresh processes. The first run order uses 4, 24, 44 and 64 ms. The second reverses the order. The software renderer uses 512-frame buffers. Handler entry, native acceptance, the first changed buffer and the output threshold each have their own timing.

## Results

All response times in the table start at the scheduled cue deadline. Each offset has eight loads.

| Cue due after release | Handler wait | First changed headphone buffer | Late changed buffers | Late output threshold |
| --- | ---: | ---: | ---: | ---: |
| 4 ms | 32.66–44.36 ms | 40.62–53.06 ms | 8/8 | 8/8 |
| 24 ms | 12.62–24.40 ms | 19.71–36.58 ms | 8/8 | 8/8 |
| 44 ms | 1.05–3.30 ms | 5.78–15.69 ms | 0/8 | 2/8 |
| 64 ms | 0.31–2.96 ms | 6.18–14.30 ms | 0/8 | 2/8 |

The 4 and 24 ms cues reached the handler in the same narrow interval after release, roughly 36 to 48 ms. At 4 ms, the entire response budget had already passed before the first measured host layout began. The wait from the deadline to that layout was 17.92 to 29.63 ms in all eight loads. The handler waited another 6.17 to 11.66 ms after that layout returned.

The 4, 24 and 44 ms cues all entered the handler before the first playback refresh. The headphone signal changed before Music replied in every load. The audio worker applied every accepted command in its first eligible callback. This puts the early delay before command acceptance, with enough delay before the first measured layout to miss the limit on its own.

At 44 and 64 ms, all 16 cues changed the headphone signal within the limit. Four still crossed the output threshold late. Each was a cue-on during the third load in its process. In the longest case, the headphone signal first changed at 8.67 ms and crossed the threshold at 104.93 ms. The reference first crossed it at 8.67 ms. Keep the output threshold as a separate acceptance measure. [Cue signal timing](r1331-cue-signal-timing.md)

## Verification

All 32 loads passed the mounted replay. Each restored the 388,443 saved waveform bins, 168 sections and eight cues. The playing deck matched 8,573,952 stereo frames with zero stream faults. `TestBuilds/r1594` retains the executable and fixture digests, run settings, phase summary and logs.

The first graph update before host layout is the next place to measure reductions. A later cue returning within budget on the Mac leaves the early cue deadline, reported freeze, physical A10X response and eight-hour set open.
