# R1520 · Give the waveform strip cache a stable owner

[R1519](r1519-waveform-strip-retention.md) found 40 strip dictionary cleanup samples through closure teardown before the first host layout. The `retain` method accounted for zero samples in that interval.

The trial keeps the strip window in a SwiftUI `StateObject`. The layout and preparation closures use the shared cache owner. The cache still publishes each window update. Tile admission, cancellation and the previous-height memory budget follow the existing rules.

Fifteen focused Mac Release tests passed. The new test checks that the third visible strip publishes a complete viewport. The iOS SDK parsed both changed source files. All 22 offscreen workspace and waveform captures matched.

## Private mix replay

The control uses the application and replay source at `f8f7ca30`, which match `3286d5df`. Each process walks 448 catalogue steps and opens the same 208-entry playlist. The browser starts 346 points open. The mounted slider loads the private R1235 mix once and repeats the load three times beside a four-second loop.

The cue is due 4 ms after the replay starts the Load gesture. The software buffer has 512 frames and the cue limit is 16.67 ms. Both immediate replies and 100 ms holds run in each order.

Each cell gives the first load and the worst repeat in milliseconds. Values are trial minus control. The display gap covers selection through transport commit.

| Reply and order | Selection to first layout | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Held, control first | +0.92 / +2.33 | +0.92 / +5.97 | −3.28 / +2.38 | +7.07 / +12.44 |
| Held, trial first | −11.23 / −8.62 | −9.75 / −7.11 | −17.48 / −9.72 | +8.56 / +10.71 |
| Immediate, trial first | −5.50 / +5.44 | −10.30 / +8.47 | −5.31 / +13.33 | −2.91 / +8.69 |
| Immediate, control first | +3.26 / +0.29 | +6.44 / +5.96 | +0.19 / +5.34 | −2.32 / +1.95 |

The worst repeat full waveform arrived later in all four pairs. With held replies, the trial worker finished the preview at 102 to 104 ms. The control worker finished at 103 to 107 ms. The interval from preview ready to opening return on the main thread reached 11 ms on both trial runs. The millisecond stage log records 0 or 1 ms on the controls.

All 32 cues exceeded 16.67 ms. All loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched all 8,517,632 stereo frames with zero stream faults.

## Held-reply profile

Time Profiler sampled another four loads on each build. The worst repeat full waveform arrived 24.11 ms later on the trial. One trial repeat recorded 12 ms from worker preview readiness to opening return on the main thread. The eight profiled cues exceeded 16.67 ms. The playing deck matched another 2,118,144 stereo frames.

| Running main-thread samples | Control | Trial |
| --- | ---: | ---: |
| Selection to first layout, SwiftUI graph updates | 741 / 790 | 767 / 802 |
| Selection to first layout, strip dictionary cleanup | 15 / 790 | 0 / 802 |
| Selection to first layout, all dictionary cleanup | 18 / 790 | 3 / 802 |
| Layout return to cue handler, Core Animation commit | 165 / 165 | 166 / 166 |

The trial removed the sampled strip dictionary cleanup. The longest post-preview interval had zero running main-thread samples. This recording excluded waiting threads. Measure thread state and task resume across that interval to locate the remaining delay.

## Decision

Archive the trial because the worst repeat waveform took longer in every ordinary pair and in the profiled runs. The cue deadline, reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1520` holds the exact patch, test binary digest, captures, replay logs and traces.
