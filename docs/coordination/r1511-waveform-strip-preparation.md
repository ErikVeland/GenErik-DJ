# R1511 · Limit preparation to missing waveform strips

[R1460](r1460-exact-height-waveform-reuse.md) retains strips for the playing deck across a browser resize. The strip task requested the full waveform index before it checked the retained bitmaps.

The trial requests only missing strips in the same draw order. A complete window needs no waveform source preparation. If the shared index is ready, a missing strip uses it. Otherwise, the raster worker indexes only the bins that the strip needs. The window includes the neighbouring bins for interpolation and retains their original source positions. The overview keeps its full-index path.

## Exact strip checks

Ten focused Mac Release tests passed. They cover window reuse, loop lookahead, the previous-height budget, browser ownership and raster alignment. The iOS SDK parsed the changed source.

The private mix probe used 388,443 saved waveform bins and 168 sections. All 241 bitmaps matched the full-index renderer, including the start, middle, end and full-track span. In the timed strip batches, the largest window needed 2,258 bins. The probe left the shared index cache empty. All 22 offscreen workspace and waveform captures also matched current main.

## Mounted replay

The Mac replay compares the trial with `1cf1937d`. Each process walks 448 catalogue steps and opens the same 208-entry playlist. A mounted slider loads the private R1235 mix once and repeats the load three times beside a four-second loop. The partly open browser starts at 346 points.

The replay keeps the mounted headphone cue due 4 ms after selection, the 512-frame buffer and the 16.67 ms cue limit. It compares immediate Music replies and 100 ms holds in both run orders.

The table gives trial minus control in milliseconds. Each cell gives the first load and the slowest repeat. Negative values mean an earlier event or a shorter gap. The display gap covers selection through transport commit.

| Reply and order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held, control first | −0.66 / +11.61 | +0.10 / +1.39 | +2.98 / −2.92 |
| Held, trial first | −3.04 / −2.25 | −5.73 / −2.03 | +3.29 / −4.75 |
| Immediate, trial first | +12.33 / −3.92 | +6.90 / +2.60 | +8.09 / +1.70 |
| Immediate, control first | −7.24 / −3.68 | −2.78 / −2.46 | −0.17 / +0.30 |

One held comparison delayed the slowest repeat cue by 11.61 ms. One immediate comparison delayed the first cue by 12.33 ms. The held pairs also delayed the first full waveform by about 3 ms. All 32 early cues exceeded the limit. The playing deck matched all 8,474,112 stereo frames.

## Recheck

The two comparisons that delayed the cue ran again in the same order.

| Reply and order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held, control first | +14.54 / +2.61 | +15.82 / −4.14 | +12.41 / +3.97 |
| Immediate, trial first | −1.02 / +1.51 | −4.90 / −1.44 | −3.51 / −3.27 |

The held recheck again delayed the slowest repeat cue. The first host layout started 9.96 ms later. The first full waveform and first cue also arrived later. The immediate recheck brought the first cue and full waveform forward. All 16 early cues exceeded the limit. The playing deck matched all 4,242,432 stereo frames.

## Decision

Archive the trial. The exact windows reduced the bins required for cold raster work. The held recheck still delayed the first handoff and the early headphone cue.

All 48 private loads reopened the mix with 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 12,716,544 stereo frames with zero stream faults. The early cue deadline, reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1511` holds the tested patch, binary digests, exact strip probe, capture results and replay logs.
