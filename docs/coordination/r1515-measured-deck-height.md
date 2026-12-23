# R1515 · Use the measured deck height for drawer requests

The [R1514 profile](r1514-waveform-strip-cache-read.md) still found SwiftUI graph work before the first layout. Each inner deck gets a height from its frame and measures that frame in its own view. The workspace also passed the height as a separate view input for drawer and section editor requests.

The deck passes its measured height with each space request. It uses the geometry reader kept after [R1354](r1354-workspace-deck-size.md). The workspace uses the same calculation to make space in the library and adjust the deck split. The front phone screen still handles a space request by applying its Performance shortcut. The iOS SDK parsed both changed views.

Six focused Mac Release tests passed. The drawer test opens FX at 156 and 204 points and checks the height it reports after the resize. The other tests cover browser ownership, hidden deck layout, waveform height reuse, pending overview and held pad cancellation.

## Mounted replay

Each Mac process walks 448 catalogue steps and opens the same 208-entry playlist. The partly open browser starts at 346 points. The mounted slider loads the private R1235 mix once and repeats the load three times beside a four-second loop.

The replay schedules the headphone cue 4 ms after it starts sending the Load gesture. It keeps the 512-frame buffer and the 16.67 ms limit. It tests immediate Music replies and 100 ms holds in both orders.

Each cell gives the first load and the worst repeat for that measure. Values are trial minus control in milliseconds. The display gap covers selection through transport commit.

| Reply and order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held, control first | −9.22 / +2.24 | −3.27 / −2.85 | +5.50 / −0.10 |
| Held, trial first | −2.01 / +1.75 | −0.01 / +7.02 | +0.01 / −9.12 |
| Immediate, trial first | −3.54 / +1.90 | −0.32 / +0.11 | −8.08 / +0.25 |
| Immediate, control first | +23.98 / −2.19 | +10.71 / −6.82 | +18.76 / −0.13 |

The first cue arrived sooner in three pairs. The slowest repeat cue took longer in those three pairs. The immediate control-first pair increased the first wait for host layout from 16.82 to 27.83 ms. The first waveform also took 18.76 ms longer in that pair.

## Recheck

| Reply and order | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held, control first | −3.07 / −0.54 | +7.57 / −5.46 | −7.97 / −7.58 |
| Held, trial first | −6.27 / +2.64 | −10.88 / +7.43 | −8.06 / −2.55 |
| Immediate, control first | +3.83 / +9.59 | +11.86 / +13.16 | +17.32 / +6.93 |

With held replies, the first cue arrived sooner in all four pairs. The worst repeat display gap grew by 7.02 and 7.43 ms when the trial ran first. With immediate replies, both control-first pairs delayed the first cue and the first full waveform.

All 56 cues exceeded the 16.67 ms limit. All 56 loads kept the drawn playlist selection and restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched all 14,873,600 stereo frames with zero stream faults.

## Immediate-reply profile

Both profiles sampled four loads. SwiftUI graph updates appeared in 889 of 946 running main-thread samples before the first host layout on the control. They appeared in 877 of 939 on the trial. The workspace deck body appeared in one control sample and zero trial samples. These traces show similar graph work on both builds.

All 370 running samples between layout return and the cue handler included a Core Animation commit. The profiled trial brought the first cue and full waveform forward. All eight profiled cues still exceeded the limit. The playing deck matched another 2,130,944 stereo frames.

The first export check treated the Load gesture and native selection as the same event. The corrected check uses the logged interval between them. It verified the cue schedule in both traces.

## Decision

Archive the trial. Both held trial-first comparisons produced longer repeat display gaps. Both immediate control-first comparisons delayed the first full waveform. All 22 offscreen workspace and waveform captures matched. The cue deadline, reported freeze and physical A10X response remain open.

`TestBuilds/r1515` holds the patch, tested binary digest, captures, traces and replay logs.
