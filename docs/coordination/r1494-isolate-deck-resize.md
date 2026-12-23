# R1494 · Isolate the resize of each deck during browser dismissal

[R1487](r1487-isolate-deck-resize.md) found extra main-thread work when both decks enlarged on selection. The raster comparisons through [R1493](r1493-fixed-waveform-layer-bounds.md) left that delay open. This replay holds each deck at its partly open height to estimate how much of the dismissal cost follows its resize.

## Mac replay

One Release executable runs four conditions. The normal workspace resizes both decks. The other conditions hold the incoming deck, the playing deck or both at the 162-point height they had before selection. The upper deck stays aligned to the top of its workspace and the lower deck stays aligned to the bottom. The browser closes, the outer deck slots resize and the mounted headphone button stays in use. The fixed height is a measurement mode in the Mac replay.

Each offline process walks 448 catalogue steps and selects the private 64-minute mix with the mounted slider in the same 208-entry playlist. It makes one first load and three repeats. The other deck plays its four-second loop. The cue falls due 4 ms after selection. The 512-frame block and 16.67 ms cue limit stay in force.

The four conditions run in forward and reverse order with a 100 ms Music reply and an immediate reply. The replay reads the actual waveform layer heights before the browser opens, after positioning the partly open browser and after the last load. That check establishes which deck stayed at the original height.

## Geometry check

The playing deck starts at a 259-point waveform height and measures 86 points with the browser partly open. After normal dismissal, the incoming waveform is 203 points and the playing waveform returns to 259. In a fixed-height condition the incoming waveform remains about 47.89 points, the playing waveform remains 86 points, or both keep those partly open dimensions. The browser closes and the lower headphone button still receives the scheduled input in all four conditions.

## Timing

Each cell gives the first load and the slowest repeat, in milliseconds. Cue time starts when the cue falls due. Time to layout starts at selection. The display gap covers selection through transport commit.

| Reply and order | Heights held | Time to first host layout | Headphone cue | Display gap |
| --- | --- | ---: | ---: | ---: |
| Held A | Neither | 32.53 / 37.11 | 54.57 / 56.90 | 45.69 / 53.78 |
| Held A | Incoming | 30.21 / 30.23 | 41.08 / 53.36 | 41.47 / 48.76 |
| Held A | Playing | 27.79 / 34.45 | 46.62 / 56.05 | 43.16 / 49.38 |
| Held A | Both | 23.44 / 26.00 | 37.98 / 39.10 | 35.57 / 40.27 |
| Held B | Neither | 21.70 / 31.97 | 36.37 / 47.35 | 35.76 / 49.10 |
| Held B | Incoming | 29.17 / 27.56 | 49.39 / 48.15 | 44.76 / 47.98 |
| Held B | Playing | 24.31 / 28.50 | 38.16 / 48.57 | 34.39 / 44.26 |
| Held B | Both | 25.19 / 27.13 | 38.37 / 45.35 | 43.94 / 46.75 |
| Immediate A | Neither | 26.56 / 27.29 | 39.59 / 46.91 | 41.58 / 44.49 |
| Immediate A | Incoming | 32.35 / 28.56 | 53.67 / 50.73 | 49.61 / 42.00 |
| Immediate A | Playing | 22.64 / 32.92 | 42.41 / 52.12 | 32.57 / 53.52 |
| Immediate A | Both | 29.22 / 23.68 | 41.96 / 38.95 | 39.71 / 44.25 |
| Immediate B | Neither | 29.73 / 32.08 | 49.02 / 51.11 | 44.29 / 48.90 |
| Immediate B | Incoming | 29.42 / 28.95 | 46.72 / 46.14 | 45.07 / 47.20 |
| Immediate B | Playing | 19.98 / 25.91 | 28.81 / 47.91 | 30.00 / 45.44 |
| Immediate B | Both | 18.31 / 24.12 | 29.22 / 43.18 | 27.14 / 36.27 |

Holding both heights shortened the slowest repeat cue by 2.00 to 17.79 ms in all four comparisons. The longest repeat wait for the first host layout fell by 3.61 to 11.11 ms. The largest repeat display gap fell by 0.24 to 13.51 ms. Holding either deck on its own improved the slowest repeat cue in two comparisons and delayed it in two.

The first cue with both heights held arrived sooner in two comparisons and later in two. All 64 timed loads restored the exact mix, 388,443 waveform bins, 168 sections and eight cues. The peer matched 16,979,968 stereo frames with zero streaming faults. Every early cue exceeded 16.67 ms.

## Main-thread profile

Two additional held-reply runs sampled the normal layout and the two-deck hold. Between selection and the first host layout, the normal run had 752 main-thread samples and the hold had 726. SwiftUI graph work appeared in 712 and 683 of those samples. Placement and sizing appeared in 115 and 103. Raster work appeared in 17 and 12. The groups overlap.

The profile still shows graph work before the first host layout with both deck heights held. The sampled stacks cover several views and give no attribution to one deck or control. The eight profiled loads matched another 2,131,968 peer stereo frames with zero streaming faults.

## Decision

Keep normal workspace sizing. The combined height change accounts for part of the slow repeat response. The next comparison should isolate the workspace graph update that remains with both heights held. The cue deadline, reported freeze and physical A10X acceptance remain open.

Six focused Mac Release tests passed, and the iOS SDK parsed the diagnostic source. `TestBuilds/r1494` retains the diagnostic patch, executable digest, settings, geometry checks, profiles and raw replay logs.
