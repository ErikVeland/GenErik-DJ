# R1660 · Measure view bodies and the Cue budget after layout

[R1659](r1600-verified-load-work.md#r1659--check-the-scheduled-graph-update-after-close) placed most running samples after browser close and before first layout in a scheduled SwiftUI update. This check measures view body duration and tests how much of the Cue deficit the whole interval can explain.

## View work during an isolated close

The existing Mac Release replay closes the partly open playlist four times. It alternates an idle Load slider with a release at the centre. Deck A waits until after Cue to start loading. Deck B plays the authorised four-second loop.

The SwiftUI template recorded no update-group or cause rows in the offscreen host. View Body (Legacy) recorded body intervals. The first recording started with the process. SwiftUI property logging reached its volume limit during the catalogue walk. A second recording attached near the end of that walk and captured property updates during all four closes. [SwiftUI profiling guide](https://developer.apple.com/documentation/xcode/understanding-and-improving-swiftui-performance)

The table uses the second recording. Replay signposts and layout timestamps align the interval from close return to first layout. The body-time totals count overlapping intervals once. The body check trims 0.3 ms from each end.

| Load and slider | Close return to first layout | Recorded body evaluations | Time in all view bodies | Time in app view bodies |
| --- | ---: | ---: | ---: | ---: |
| First, idle | 14.75 ms | 216 | 2.64 ms | 1.70 ms |
| Repeat, released | 14.70 ms | 238 | 2.13 ms | 1.33 ms |
| Repeat, idle | 20.75 ms | 238 | 3.11 ms | 2.06 ms |
| Repeat, released | 22.59 ms | 238 | 3.47 ms | 2.22 ms |

The launch recording also counted 216 bodies on the first close and 238 on each repeat. Its app body totals ranged from 1.19 to 2.17 ms. The late recording logged six property updates before layout on the first close and eight on each repeat. Each recorded property address updated once per close. The identified owners include the overview controls and waveform raster window. An update event alone cannot establish a change in value.

The profilers change timing. Use these captures for view attribution. All eight profiled loads restored the saved waveform, sections and cues. The peer matched 2,214,912 stereo frames with zero stream faults. All 73 checked buffers matched after the Cue fade.

## How much time remains after layout

The table uses recorded headphone timings from the ordinary [192-load replay](r1647-sustained-mounted-playlist.md) and the [16 isolated closes](r1655-isolated-close-contact.md). The last two columns subtract whole measured intervals from those times and hold all other intervals fixed. They show an arithmetic scenario. A live change can also change the audio buffer phase.

| Workload | Recorded misses over 16.67 ms | Subtract close return to first layout | Also subtract both host layouts |
| --- | ---: | ---: | ---: |
| Partly open, first full Load | 1 of 1 | 0 of 1 | 0 of 1 |
| Partly open, repeat full Loads | 191 of 191 | 183 of 191 | 70 of 191 |
| Partly open, isolated close | 8 of 8 | 7 of 8 | 5 of 8 |
| Expanded, isolated close | 8 of 8 | 4 of 8 | 1 of 8 |

In the full replay, 3.46–10.29 ms elapsed from the second layout's return to the Cue handler. Native acceptance took another 2.92–4.41 ms. The first changed buffer then took 0.18–11.77 ms. The largest repeat response after both subtractions was 22.72 ms.

Keep the verified dismissal and waveform paths. Measure main-thread work after the second layout alongside the scheduled graph update. Reuse the existing Cue markers to check handler entry, native acceptance and buffer output on the same clock.

`TestBuilds/r1660` holds the settings, trace exports, clock alignment and timing checks. The profiled app source matches `1799b8b8`. The reported freeze, physical A10X comparison and eight-hour set remain open.
