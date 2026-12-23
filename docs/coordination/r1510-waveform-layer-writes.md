# R1510 · Avoid equal waveform layer writes

[R1509](r1509-catalogue-dismissal-cost.md) found Core Animation commits between the first host layout and the headphone cue handler. This trial examines repeated layer property writes in the scrolling waveform.

The trial writes the horizontal layer transform only when its translation changes. A new strip presentation at the same size keeps the current root bounds. The strip slots still accept new images, positions and crop rectangles.

A Mac `CALayer` probe compared changed and equal assignments. Core Animation sent one property change notification per changed value. The trial skips the equal setter calls before Core Animation receives them. The mix replay measures display intervals.

Seven focused Mac Release tests passed. They cover strip placement, loop jumps, exact-height reuse, the pending opening and browser ownership. The iOS SDK parsed the changed file.

## Private mix replay

The control uses the application source at `3c285db4`. Each process walks 448 catalogue steps and opens the same 208-entry playlist. The mounted slider loads the private R1235 mix once and repeats the load three times. The browser starts at 346 points. The playing deck holds a four-second loop.

The mounted headphone cue is due 4 ms after selection. The replay keeps the 512-frame buffer and 16.67 ms limit. Held and immediate Music replies each run once in both orders.

The table gives trial minus control in milliseconds. Each cell gives the first load and the slowest repeat for that measure. Negative values mean an earlier event or a shorter gap. The display gap covers selection through transport commit.

| Reply and order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held, control first | −5.10 / −3.84 | +1.62 / −2.16 | +0.28 / +0.91 |
| Held, trial first | −13.34 / −1.43 | −8.78 / −1.06 | +1.22 / −10.71 |
| Immediate, trial first | +4.40 / −7.09 | +10.56 / −6.95 | +8.16 / −5.38 |
| Immediate, control first | −9.66 / −4.41 | −13.30 / −5.01 | −11.64 / −4.43 |

The slowest repeat cue and worst repeat display gap improved in every pair. One immediate-reply order delayed the first cue by 4.40 ms and the first full waveform by 8.16 ms. All 32 early cues exceeded the limit. The playing deck matched all 8,501,760 stereo frames.

## Immediate-reply recheck

| Order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Trial first | −5.62 / −0.80 | −7.03 / −7.91 | −12.05 / −10.12 |
| Control first | +5.50 / −7.42 | +1.24 / −6.00 | −4.86 / −10.05 |

The slowest repeat cue and worst repeat display gap improved again in both orders. The first cue gain switched between run orders. Both first full waveforms arrived sooner. All 16 early cues exceeded the limit. The playing deck matched all 4,261,888 stereo frames.

## Decision

Keep the layer guards. The slowest repeat cue arrived 0.80 to 7.42 ms sooner across all six pairs. The worst repeat display gap fell by 1.06 to 7.91 ms. The first cue still varied with run order.

All 22 offscreen landscape and portrait captures matched the R1502 workspace and waveform reference pixels. All 48 private loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched all 12,763,648 stereo frames with zero stream faults. Every early cue exceeded 16.67 ms. The reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1510` holds the tested patch, binary digests, probe, captures and replay logs. The first capture launch stopped at a missing output directory. The rerun created the directory and produced all 22 matched pairs.
