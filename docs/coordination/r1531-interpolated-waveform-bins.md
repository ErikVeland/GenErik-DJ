# R1531 · Reuse the adjacent bin values within a waveform draw

[R1530](r1530-detail-waveform-acceptance.md) moved detail drawing past transport commit and increased the wait for the full waveform. This trial measures work inside the existing draw. Neighbouring columns can interpolate between the same pair of bins. The trial reads each pair once and reuses the upper extent when the next pair starts.

The draw keeps the same interpolation, three layers and decoded limits. The cache is local to one draw. The wider overview still uses range queries. The Mac probe reads the 388,443 verified bins for the private R1235 mix. It saves the exact column positions and all three height values at the opening, middle and end.

## Exact output and drawing CPU

The control probe links the existing `TDJCore` Release object. Its source matches `main` at `258d7d74`. The trial links the same probe against the changed object. The isolated timing excludes the index build and Core Animation. Each batch makes 60 draws. The second comparison reverses the run order.

| Viewport | Columns | Control median CPU per batch | Trial median CPU per batch |
| --- | ---: | ---: | ---: |
| Opening | 1,016 | 0.352–0.360 ms | 0.254–0.257 ms |
| Scrolling fallback | 512 | 0.180–0.185 ms | 0.145 ms |
| Detail at 2× | 2,032 | 0.705–0.717 ms | 0.499–0.503 ms |
| Full overview | 1,016 | 0.564–0.572 ms | 0.570 ms |

All 12 viewports matched byte for byte across both orders. Median detail sampling CPU fell by 19–30% across the tested sizes. The opening and detail batches saved about 2–4 µs per draw on this Mac. Full overview CPU stayed close to the control. These values measure the column calculation.

All ten focused Mac Release tests passed. They cover range queries, interpolation at each boundary, original pixels, partial coverage, section edges and loop jumps. The iOS SDK parsed the changed source.

## Mounted cue and waveform timing

The control executable matches the app and test source on `main` at `258d7d74`. Each process walks 448 catalogue steps and opens the same 208-entry playlist. The browser starts at 346 points. The Load slider selects the private mix once and repeats it three times. The other deck plays a four-second loop. The software renderer uses 512-frame blocks and the 16.67 ms cue limit.

Each cell gives trial minus control in milliseconds for the first load and worst repeat. The cue column measures the first headphone block with a changed sample. The display gap covers selection through transport commit.

| Reply, cue and run order | Cue time | Full waveform | Display gap |
| --- | ---: | ---: | ---: |
| Immediate, 4 ms after load request, control first | +2.35 / −8.61 | +14.65 / +12.23 | +19.22 / +8.92 |
| Immediate, 4 ms after load request, trial first | −7.88 / −3.52 | −0.88 / +2.12 | −0.43 / −5.94 |
| Held, 4 ms after selection, control first | −5.42 / +11.02 | +12.03 / +7.62 | −4.07 / +2.11 |
| Held, 4 ms after selection, trial first | +7.93 / −4.91 | +9.62 / −0.69 | +3.61 / −4.32 |
| Immediate, load-request recheck, control first | +6.50 / −4.04 | +0.89 / +0.15 | +0.35 / +9.11 |

Late load-request signals fell from five to two across 12 loads per version. All 16 selection-time cues missed the limit. The first held-reply full waveform arrived 9.62 and 12.03 ms later. The stage log places most of that delay between worker resume and main-thread receipt. The immediate recheck shortened the slowest repeat cue and reproduced the longer display gap.

All 40 loads restored 388,443 bins, 168 sections and eight cues. The playing deck matched 10,614,272 stereo frames with zero streaming faults.

## Decision

Archive the trial. The isolated calculation took less CPU and produced identical waveform columns. The mounted replay still delayed the first full waveform in both held-reply orders. The worst repeat display gap also grew in the immediate recheck. The reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1531` holds the exact patch, executable digests, column comparisons, replay settings and logs. The repository check reports the same ten historical archive links as the control.
