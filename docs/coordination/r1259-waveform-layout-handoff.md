# R1259 · Compare a shared waveform layout

The [handoff profiles](r1258-main-queue-handoff.md) found stack sizing in 16 of 61 first-load samples between the header update and transport request. The waveform detail normally creates a horizontal stack as it switches from the pending opening to the loaded deck. The slicer is the only detail control that needs a second column.

The trial used a shared layout for the pending and loaded detail. It used `ZStackLayout` for a single child and `HStackLayout` when the slicer strip was visible. SwiftUI can switch the layout while it retains the state of children that keep their identity. The waveform touch layer still mounts for a loaded deck and uses the same load ID. [Apple AnyLayout documentation](https://developer.apple.com/documentation/swiftui/anylayout)

The Mac used the private 64-minute mix and four-second peer loop. Each process made one first load and seven repeats. Both browser states ran in both version orders with scheduled layout. Immediate replies used a cue at 4 ms. Held replies used a 100 ms source delay and cues due at 106, 109, 112 or 115 ms.

## Immediate replies

| Measure | Current layout | Shared layout |
| --- | ---: | ---: |
| Worst first queue gap through transport commit | 23.19 ms | 23.72 ms |
| Worst first wait from load request to transport request | 17.92 ms | 18.69 ms |
| Median first host layout CPU during that wait | 3.30 ms | 3.35 ms |
| Repeat gaps over 16.67 ms through saved writes | 2 of 28 | 3 of 28 |
| Worst simulated cue response | 15.58 ms | 16.93 ms |

One first cue missed the 16.67 ms limit on the trial. The cue observer updated at about 20.86 ms. The app requested the load at about 24 ms. The cue delay arose before the ready waveform mounted.

## Held replies

| Measure | Current layout | Shared layout |
| --- | ---: | ---: |
| Worst first queue gap through transport commit | 20.62 ms | 22.61 ms |
| Median first host layout CPU from load request to transport | 3.01 ms | 3.00 ms |
| Repeat gaps over 16.67 ms through saved writes | 15 of 28 | 15 of 28 |
| Worst simulated cue response | 19.12 ms | 20.13 ms |
| Cue responses over 16.67 ms | 1 of 32 | 2 of 32 |

The slowest trial cue was due at 108.98 ms. A 19.21 ms queue gap began at 104.63 ms. It contained the load request at 111.71 ms and the transport request at 123.45 ms. The cue reached its observer at 129.11 ms. The cue on the matched repeat responded in 1.74 ms. The queue gap establishes the delayed callback. Main-thread CPU accounted for 12.29 ms of that interval.

The host layout calculation counts passes that started and ended between the load and transport requests. It measures work inside the test's AppKit host layout calls. Other view graph and layer work can run outside these calls.

## Render and touch checks

Five focused Mac tests passed. They covered the pending waveform height, cancellation of touches during a Music selection, opening waveform continuity, browser dismissal and section colours. The first render comparison matched 20 of 24 images. Four normal deck A images differed by one colour step per affected channel.

The isolated repeat test rendered both versions in fresh processes. All 24 decoded images matched. An initial render and its repeat differed by one colour step in two images on each version. The render set covered both decks in normal, effects and freeze views, with both waveform sources. The first sandboxed render run stopped in the Vision check. The isolated runs used local Vision access.

The first queue gaps and late cues rule out the trial. All 128 replay loads kept the peer loop, full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The Mac replay used simulated input and an offscreen window. The reported 13-second freeze and A10X acceptance remain open.

`TestBuilds/r1259` holds the source patch, binary digests, render comparisons and paired timing logs.
