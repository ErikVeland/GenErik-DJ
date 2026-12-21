# R1245 · Time view bodies around the first load

The [main-thread samples](r1242-first-gap-profile.md) put view graph updates and layer commits inside the first queue gap. This check looked for the view bodies that ran during the gap on the [per-deck cue build](r1244-cue-display.md).

The first Mac capture used the SwiftUI Instruments template. Its four retained loads passed. The SwiftUI update tables contained zero rows for the offscreen test host. The first 33.20 ms queue gap crossed transport commit during this capture.

## View bodies

The Mac opened the pad row on the loading deck. It made one first load and three repeats per process. It ran both browser orders with the four-second peer loop. The probe measured 20 view types and logged when the deck published saved sections and cues. Its intervals ended when each body returned.

| Browser and order | Gap through commit | CPU in measured bodies | Gap after commit | CPU in measured bodies |
| --- | ---: | ---: | ---: | ---: |
| Closed first | 17.39 ms | 0.79 ms | 18.33 ms | 0.76 ms |
| Expanded second | 19.11 ms | 0.33 ms | 20.08 ms | 0.67 ms |
| Expanded first | 17.06 ms | 0.73 ms | 17.34 ms | 0.72 ms |
| Closed second | 16.95 ms | 0.74 ms | 22.85 ms | 0.75 ms |

The deck published sections and cues inside all four first gaps after commit. The two publications were 0.32 to 0.33 ms apart. The probe captured 17 body evaluations in each gap. The main thread used 16.12 to 17.05 ms of CPU in those gaps.

The longest repeat gap ending after commit was 15.43 ms. It crossed commit and contained 0.68 ms of measured body CPU. The other repeats took 9.16 to 12.48 ms in that interval. Treat these timings as diagnostic measurements.

## Host layout

A second probe timed `NSHostingView` layout and constraint updates. It repeated both browser orders. Layout time can include body evaluations, so the two CPU totals can overlap.

| Browser and order | Gap through commit | Host CPU | Gap after commit | Host CPU |
| --- | ---: | ---: | ---: | ---: |
| Closed first | 19.62 ms | 4.32 ms | 18.65 ms | 4.27 ms |
| Expanded second | 17.03 ms | 3.36 ms | 18.31 ms | 4.45 ms |
| Expanded first | 19.50 ms | 16.59 ms | 20.41 ms | 4.47 ms |
| Closed second | 16.41 ms | 3.39 ms | 17.80 ms | 4.34 ms |

The expanded first run used 16.41 ms of CPU during one layout call. The replay forced this layout after selection. The Mac had already requested the provider. The [saved A10X reports](r1232-display-stages.md) place the longest device gaps before the provider request.

After transport commit, the main host layout pass started about 7 ms after section publication. One run also had a brief earlier pass. The layout and constraint calls account for about 4.4 ms. The other view graph and layer work during the gap still needs a check.

All 36 loads kept the full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The 13-second freeze and physical A10X acceptance remain open.

`TestBuilds/r1245` holds the trace, source patches, binary digests and summaries. `TestBuilds/r1237` holds the `rebound-r1245` replay logs and settings. The app and test source use the original code after the probes.
