# R1658 · Keep tile width through the fixed loop interior

[R1657](r1657-fixed-loop-interior.md) removed slow draws in the estimated loop interior and shortened the waveform handoff. In both expanded comparisons, the slowest repeat Cue took longer. Those slowest cases waited another 2.56–3.92 ms from the second layout to the Cue handler.

The candidate keeps the existing Canvas width when the fill stops moving. Both loop states use the same tile proposal. A visible vertical edge still follows its source frame. The prior image probe matched all 1,376 cases with this geometry.

## Mounted comparison

The Mac Release executable uses the same R1235 playlist, expanded browser and 103,277-row catalogue as R1657. After 448 catalogue steps, each process makes one first Load and 11 repeats. The peer plays its four-second loop while Music holds each reply for 100 ms. The Cue clock uses 512-frame buffers and the same 16.67 ms limit.

The moving and fixed modes use one binary and run in both orders. The probe records slow layer draws and source handoff. The replay records display intervals, the first changed Cue buffer and full waveform timing.

## Draws and source handoff

| Run order | Peer draws over 4 ms, moving → fixed | Draws in the estimated loop interior, moving → fixed | Worst repeat source handoff, moving → fixed |
| --- | ---: | ---: | ---: |
| Moving first | 49 → 14 | 17 → 0 | 4.80 → 0.96 ms |
| Fixed first | 36 → 15 | 11 → 0 | 10.94 → 3.94 ms |

The biggest draw still took 12.95 ms. The estimated interior uses the pre-roll phase and the draw timestamp. The check leaves a margin around both interior boundaries.

## Display and Cue

Each cell gives fixed minus moving in milliseconds. The first Load and the slowest repeat appear in that order.

| Run order | First host layout | Longest display interval | First changed Cue buffer | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Moving first | +5.72 / +1.00 | +7.51 / +1.64 | +11.30 / +6.03 | −6.93 / +4.78 |
| Fixed first | +3.85 / +2.79 | +6.13 / +1.31 | −4.40 / −2.74 | −3.58 / −7.95 |

The pre-roll estimate places all four first releases in the moving-edge phase. From close return to first layout, the first fixed runs took 3.59–4.82 ms longer. The source of the early layout delay remains open.

Both layouts finished before the slowest repeat Cue in each run. The interval from the second layout to that Cue handler took 3.12–3.28 ms with the fixed interior and 3.34–3.67 ms with the moving Canvas.

In the moving-first pair, the worst repeat Cue took 6.03 ms longer. The Cue handler began 0.89 ms later and the wait from handler to changed buffer grew by 5.14 ms. In the reverse order, the worst repeat buffer arrived 2.74 ms sooner. Slow peer draws had zero measured overlap with the early Cue waits.

Archive the candidate. The first and worst repeat display interval grew in both expanded comparisons. The expanded comparison stopped at the display gate.

Nine focused Mac Release tests passed, including 30 exact app pixel comparisons. The iOS SDK parsed both application files. All 48 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 7,110,656 stereo frames with zero stream faults. All 1,128 checked headphone buffers matched after the fade. Every Cue missed 16.67 ms.

`TestBuilds/r1658` retains the exact candidate, binary digest, layouts, phase estimates and paired results. The app source uses `cb725df3` plus the experiment patch. The reported freeze, A10X response and eight-hour set remain open.
