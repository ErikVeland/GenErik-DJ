# R1630 · Overview cue drawing during waveform handoff

In the 16 control loads from [R1629](r1629-load-contact-state.md), the transport asset worker finished in 2.01–2.26 ms. The main thread took another 8.91–15.78 ms to receive its result. The source worker took 0.06–0.13 ms. The two slow expanded repeats in the archived trial spent most of their extra time in different phases.

The [R1628](r1628-pre-dismissal-graph.md) Time Profiler samples show SwiftUI graph updates and Core Animation during the asset receipt wait. The overview cue drawing closure was the closest named drawing frame in 23 samples with the native list and 22 with the SwiftUI list. The samples came from repeat loads. SwiftUI formats the cue numbers for the current locale each time the canvas draws.

The trial reuses the styled labels for the eight hotcue slots until the locale changes. It draws the same flags in slot order. Slots outside the normal range keep their existing formatting. A Mac draw probe matched all 96 pixel comparisons across eight locales, two directions, two widths and three scales. Median canvas CPU time fell from 369 to 186 µs in 64 alternating pairs. This measures the isolated cue flags.

## Mounted R1235 replay

The Mac loads the authorised 64-minute mix beside a four-second peer loop. Both browser heights use the native list, a 100 ms Music reply hold and 512-frame audio blocks. Each process makes one first load and three repeats. The table gives trial minus control in milliseconds for the first load and the slowest repeat for each measure.

| Browser and order | First changed Cue buffer | Longest display gap | Asset receipt wait | Full waveform | Transport commit |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open, control first | −9.74 / +8.37 | −3.39 / +11.65 | −0.02 / −0.56 | −10.42 / +1.32 | −11.80 / +1.13 |
| Partly open, trial first | −11.10 / −1.58 | −12.87 / −12.42 | +1.30 / −0.70 | +12.74 / +3.12 | +12.69 / −6.29 |
| Expanded, trial first | +0.94 / +4.60 | +4.31 / +3.13 | +0.24 / −0.48 | −2.20 / −3.14 | −2.06 / −0.47 |
| Expanded, control first | +15.55 / −8.03 | +13.82 / −7.50 | −2.41 / −0.67 | −5.75 / +0.41 | −4.53 / +0.70 |

The slowest repeat asset wait shortened by 0.48–0.70 ms in all four pairs. The first expanded Cue and the slowest partly open full waveform took longer in both orders. All 32 early Cues missed the 16.67 ms limit. Archive the trial and keep the current waveform path.

## Verification

Six focused Mac checks passed, including exact pixels across changes to the locale. The iOS SDK parsed the changed source. An existing section clipping test failed the same five cases on both binaries.

All 32 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched all 8,489,984 stereo frames with zero stream faults. All 777 checked headphone buffers matched after the fade. The physical A10X response, reported freeze and eight-hour set remain open.

`TestBuilds/r1630` holds the phase summary, stack samples, draw probe, source patch, binary digests and replay logs.
