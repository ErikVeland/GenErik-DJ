# R1602 · Trace layout after a waveform cache hit

[R1601](r1601-playing-waveform-resize-trace.md) found late Cue responses even when the playing deck reused all three visible waveform strips. This check runs Time Profiler with the same trace executable and the same playlist at both browser heights. Deck A loads the authorised 64-minute mix, Deck B plays its four-second loop, and Music holds each reply for 100 ms.

Both profiles use the R1601 binary from `7425c353` plus its temporary trace patch. The waveform events and the Cue signpost share the replay clock. The table counts running main-thread samples and trims 0.3 ms at each end of a window. Categories can overlap.

| Browser and waveform state | Loads | Close return to first host layout | SwiftUI graph samples |
| --- | ---: | ---: | ---: |
| Partly open, exact raster hit | 3 | 20.64 to 23.45 ms | 598 of 630 |
| Partly open, Canvas after loop wrap | 1 | 25.58 ms | 237 of 250 |
| Expanded, existing raster at full height | 4 | 12.98 to 15.74 ms | 515 of 532 |

On the three exact hits, 10.09 to 12.07 ms passed before the first waveform evaluation used the cached tall strips. SwiftUI graph work appeared in 309 of 315 samples in that interval. Another 6.47 to 7.50 ms passed before the cache retention call began. All 190 samples in that interval included graph work. The profiler named no app function in 488 of the 630 cache-hit samples before first host layout.

All eight profiled loads restored 388,443 waveform bins, 168 sections and eight cues. Deck B matched 2,166,784 stereo frames with zero stream faults.

## Deck height in the space request

The outer deck view receives the new height during resize. It uses that height only if a drawer or section editor asks for more room. The trial supplies the measured height with that request. The deck still uses its current geometry to lay out the controls and waveform.

Separate debugger runs counted evaluations from native selection to first host layout. Timestamp alignment matched four mounted loads per build and excluded startup layout. On each load, the trial reduced the two outer deck evaluations to zero and the two deck body evaluations to one. Both versions evaluated the geometry-dependent content twice. Debugger pauses caused the Cue-order check to fail in both runs. Use the counts from those runs and the timings from the uninterrupted comparison below.

The timing control matches the current application and replay source. Both versions load from the partly open browser with Music held. Each version runs first once. Changes below are in milliseconds. Each cell gives the first load and the slowest repeat.

| Build order | First host layout | First changed Cue buffer | Longest display gap overlap | Full loaded waveform |
| --- | ---: | ---: | ---: | ---: |
| Control first | −0.83 / +3.19 | −3.62 / +8.31 | −5.25 / +6.96 | −3.52 / −0.80 |
| Trial first | +1.32 / +4.30 | −1.78 / +5.27 | +7.17 / +4.55 | +7.59 / +2.73 |

The slowest repeat Cue and longest repeat display gap both took longer in both orders, even though the trial removed the outer deck evaluations. Archive the patch after the held-reply comparisons. The geometry-dependent content still runs on both decks before layout.

Four focused Mac Release tests passed across 14 cases. The first build caught a front-screen caller that still used the old callback signature. The adjusted source passed the iOS syntax check. All 16 timing loads restored the saved preparation and kept the playing deck sample-exact. `TestBuilds/r1602` retains the exact patches, binary digests, profile exports and replay logs. The physical A10X response, reported freeze and eight-hour set remain open.
