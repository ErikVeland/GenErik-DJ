# R1514 · Read the waveform strip cache once per drawing update

The [R1513 control trace](r1513-music-selection-preparation-readout.md) has 15 samples in strip-cache dictionary cleanup before the first host layout. The scrolling waveform reads SwiftUI state to check coverage. It reads the same state again for each of the five presentation strips.

The trial reads the cache once. It uses that value for the coverage check and each strip lookup in the same drawing update. The renderer still uses the worker and the existing cache budget.

Nine focused Mac Release tests passed. They cover strip placement, loop jumps, exact-height reuse, cache budget, pending waveform ownership and browser dismissal. The iOS SDK parsed the changed view. The first build stopped at symbol generation under the sandbox. The retry completed that step and ran the tests.

## Mounted replay

Each Mac process walks 448 catalogue steps and opens the same 208-entry playlist. The partly open browser starts at 346 points. The mounted slider loads the private R1235 mix once and repeats the load three times beside a four-second loop.

The headphone cue is due 4 ms after selection. The replay keeps the 512-frame buffer and the 16.67 ms limit. It tests immediate Music replies and 100 ms holds in both orders.

Each cell gives the first load and the worst repeat for that measure. Values are trial minus control in milliseconds. The display gap covers selection through transport commit.

| Reply and order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held, control first | +5.82 / +7.22 | +5.57 / −0.61 | +6.68 / +1.09 |
| Held, trial first | −5.66 / −0.52 | −9.02 / −2.82 | +0.46 / −8.97 |
| Immediate, trial first | +1.33 / −7.18 | −5.22 / −9.24 | +2.06 / −7.94 |
| Immediate, control first | +7.38 / +1.84 | +2.10 / +0.93 | −0.33 / +0.29 |

The first cue took longer in three pairs. The slowest repeat cue took longer in the two control-first pairs. Both trial-first pairs shortened the worst repeat display gap and full waveform wait.

## Control-first recheck

| Reply | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held | −10.07 / +6.67 | −5.62 / +10.80 | −2.39 / −1.28 |
| Immediate | −12.04 / −1.71 | −4.85 / −1.86 | −2.86 / +2.52 |

The held recheck repeated the slowest repeat cue delay. Its worst repeat display gap also grew by 10.80 ms. The immediate recheck brought both cue measures forward and delayed the slowest repeat full waveform.

All 48 cues exceeded the 16.67 ms limit. All 48 loads kept the drawn playlist selection and restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched all 12,715,008 stereo frames with zero stream faults.

## Held-reply profile

The two traces sampled four loads per build. Dictionary cleanup accounted for 18 of 978 running main-thread samples before first layout on the control. It accounted for 17 of 843 on the trial. SwiftUI graph updates still accounted for about 94% of the samples on each build.

Every running sample between the first layout return and the cue handler included a Core Animation commit. The eight profiled loads kept the playing deck sample-exact across another 2,127,360 stereo frames. The profiled control reached a 16.86 ms software render gap. Use the unprofiled runs for the timing comparison.

## Decision

Archive the trial. The held control-first pairs both delayed the slowest repeat cue. All 22 offscreen workspace and waveform captures matched. The reported freeze, cue deadline and physical A10X response remain open.

`TestBuilds/r1514` holds the patch, build logs, binary digest, captures, traces and replay logs.
