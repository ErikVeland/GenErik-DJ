# R1603 · Fit the loop return in the waveform cache

[R1601](r1601-playing-waveform-resize-trace.md) found a temporary Canvas preview after the playing deck wrapped its loop while the browser was open. The tall waveform cache still matched the deck geometry. It held the earlier viewport and lacked the strips for the loop return.

The strip renderer keeps exact pixels for the part of the image occupied by the waveform. It omits transparent rows above and below it. Each layer places the stored rows at their original height and position. A strip with no signal path stores one row and repeats it vertically. That also preserves the tint over a part of the source that the app has yet to decode.

The first prototype changed a few antialiasing values when it drew the shape directly into a shorter bitmap. The revised worker draws the same pixels as the full-size renderer and copies the rows it needs. The previous-height cache still uses its 8 MiB limit. The worker can hold the full raster buffer and the compact image briefly during the copy.

## Exact playback geometry

The Mac probe uses the authorised peer recording from the R1235 mix. It uses the four-second loop, a 2.5-second viewport and a 1,004 × 259-point closed waveform at 2× scale. The seven-strip window covers the loop tail, loop return and lookahead. The original full-size bitmaps for that window need 13.94 MiB.

| Waveform | Compact window | Exact return strips after the browser height change |
| --- | ---: | --- |
| Opening preview | 2.01 MiB | All three |
| Completed waveform | 7.05 MiB | All three |

The original cache misses the return in both cases. The compact cache reuses the same image objects across the height change and keeps all three strips at the tail. Twelve Mac compositor captures compared the tail and return at three scroll positions each. Every pixel matched the full-size renderer.

## Mounted timing and audio

The offline replay loads the authorised 64-minute R1235 mix while the peer loops for four seconds. Each process uses the mounted Load slider for one first load and three repeats. The partly open comparisons use both run orders with 100 ms held replies and immediate replies. The immediate mode has two additional pairs. The expanded browser runs once per reply mode in opposite build orders.

Each cell gives the range of changes from the control. Negative values mean an earlier event or shorter wait. The changed buffer measures the first difference in the headphone signal.

| Browser and Music reply | First changed buffer | Slowest repeat changed buffer | Longest repeat display gap during load |
| --- | ---: | ---: | ---: |
| Partly open, held | −20.98 to −0.77 ms | −1.48 to +0.60 ms | −4.88 to +1.55 ms |
| Partly open, immediate | −2.76 to +7.19 ms | −3.18 to +7.69 ms | −2.00 to +5.23 ms |
| Expanded, held | +9.56 ms | +0.84 ms | −5.14 ms |
| Expanded, immediate | −1.82 ms | −2.11 ms | −0.28 ms |

The first partly open Cue with an immediate reply took longer in three of four pairs. The same-build replay previously measured first-cue variations up to 16.11 ms. The worst partly open immediate response across all four pairs was 59.94 ms on the control and 58.07 ms on the revision. The 16.67 ms limit remains open. Keep the waveform continuity change and treat the Cue and display timings as mixed. [Same-build replay](r1536-replay-repeatability.md)

All 64 mounted loads restored 388,443 bins, 168 sections and eight cues. The playing deck matched 17,132,032 stereo frames with zero stream faults. All 1,651 checked headphone buffers after the fade matched their target. Two low-level passages crossed the threshold 74 to 85 ms after the first signal change. In both cases the independent reference crossed it in the same buffer. [Cue fade readback](r1595-cue-fade-readback.md)

Nine focused Mac Release tests passed. They check the byte limit, exact pixels at three scales, loop return and layer placement. The iOS SDK parsed both source files. `TestBuilds/r1603` retains the first raster and layer checks, the final exact patch and executable digests, and the replay logs. Physical A10X response, the reported freeze and the eight-hour set remain open.
