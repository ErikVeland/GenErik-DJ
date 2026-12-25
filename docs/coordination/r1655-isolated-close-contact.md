# R1655 · Close the browser with the Load slider idle

[R1639](r1639-isolated-browser-dismissal.md) reproduced late Cue before the incoming deck started loading. That replay armed and released the mounted Load slider immediately before calling the browser close action.

One Mac Release executable alternates an idle slider with a real slider release. Both cases use the same scheduled Cue and call the same browser close action. The real release ends at the centre of the slider. The idle case keeps the same three 40 ms settle intervals. The mounted slider uses the tablet spring.

Each process selects the same occurrence in the 208-entry playlist. The partly open and expanded browser each run four closes in both orders. Deck B keeps its four-second loop. The test checks that deck A has the same generation and phase, with no incoming load owner, until after the Cue measurement.

The measurements distinguish contact release, the close call and the wait from close return to the first host layout. The layout probe records only passes that finish before the Cue handler. The first changed headphone buffer still has a 16.67 ms limit at 512 frames.

## Timing in the ordinary replay

| Browser and slider | Close call | Close return to first layout | First changed Cue buffer | Over 16.67 ms |
| --- | ---: | ---: | ---: | ---: |
| Partly open, released | 2.13–3.08 ms | 15.39–19.98 ms | 33.65–43.83 ms | 4 of 4 |
| Partly open, idle | 0.19–0.22 ms | 19.20–24.06 ms | 35.77–53.31 ms | 4 of 4 |
| Expanded, released | 2.20–3.08 ms | 6.34–8.18 ms | 20.37–32.31 ms | 4 of 4 |
| Expanded, idle | 0.17–0.24 ms | 7.19–9.56 ms | 19.38–31.18 ms | 4 of 4 |

With the slider idle, the close call took 1.91–2.88 ms less in the matched comparisons. The wait from close return to first layout grew in seven of eight comparisons. Both layouts ran after the close call and before the Cue handler in all 16 cases.

The first changed Cue buffer took 2.13–10.88 ms longer at each matched partly open load with the slider idle. The idle case includes one first load and three repeats at each browser height. The worst partly open first changed Cue took 53.31 ms before the incoming load started.

All 16 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 4,267,008 stereo frames with zero stream faults. All 148 checked headphone buffers matched after the fade. Three focused Mac Release tests passed.

## Where the main thread runs

One separate Time Profiler run repeats the partly open comparison. The trace aligns each close and both layouts with the replay clock. Counts below describe running main-thread samples. The ordinary replay supplies the timing comparison.

| Sample group across two closes per trigger | Released | Idle |
| --- | ---: | ---: |
| Browser visibility setter during the close call | 53 of 55 | 0 of 5 |
| Scheduled SwiftUI transaction after close and before first layout | 370 of 374 | 390 of 395 |
| Native table between the first and second layouts | 31 of 32 | 27 of 29 |

The idle slider removes the observed synchronous graph flush inside the visibility setter. The later SwiftUI transaction and the native table work between layouts still run. Both routes reach two layouts before Cue. The profiled loads matched another 1,075,200 stereo frames.

Keep the Load slider path. This comparison locates the larger cost after the close call, before the first layout. It narrows the work to the scheduled graph update even when the incoming deck and the slider are idle.

`TestBuilds/r1655` holds the test-only patch, binary digest, settings, logs and clock-aligned profile counts. The app source matches `aeb89ad2`. The reported freeze, physical A10X response and eight-hour set remain open.
