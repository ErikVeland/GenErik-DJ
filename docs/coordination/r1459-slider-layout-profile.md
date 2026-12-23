# R1459 · Compare the deck resize during slider loads

The R1235 private replay loads the 64-minute mix beside a four-second loop. The Mac now profiles the mounted Load slider and the direct command on the same source. [R1458](r1458-browser-slider-replay.md)

## Profile after release

Both Time Profiler runs started with the browser partly open. Each process walked 448 catalogue steps and then loaded the mix four times. Four transport signposts per trace aligned the clock offsets within 0.035 ms.

| Input | Main thread in the trace | Model selection to first host layout | SwiftUI graph samples in that interval | Core Animation samples from layout return to first callback |
| --- | ---: | ---: | ---: | ---: |
| Mounted slider | 8575409 | 13.83 to 28.85 ms | 73 of 79 | 28 of 30 |
| Direct command | 8578363 | 16.19 to 25.59 ms | 77 of 83 | 29 of 30 |

The main thread ran for almost all of the interval before the first host layout. The first slider load spent 0.96 ms blocked in a Core Animation image queue commit. Samples can include more than one kind of work. The trace leaves the cost of individual views open.

The main thread received the prepared source 8.66 to 9.82 ms after the worker finished.

The first slider trace missed scheduler activity during the largest early catalogue queue gap. The replay counted 28.73 ms of main-thread CPU there, while the incomplete trace showed a blocked thread. The phase analysis uses the fully recorded load windows. Both profiled replays passed the source and peer audio checks.

## Paired slider replays

On the partly open start, browser dismissal gives the decks more height. On the expanded start, the app keeps the deck pair at its closed-browser height while it clips the decks. Both paths use the mounted Load slider and the same Music reply.

Each process walked 448 catalogue steps, then ran one first load and three repeats. The cue fell due 4 ms after input dispatch. The 512-frame software buffer and 16.67 ms cue limit stayed in force. Three focused timing and ownership tests passed, along with the initial expanded-browser load.

Each cell gives the partly open start followed by the expanded start. Times are in milliseconds. Display gaps cover the interval from input dispatch to transport commit.

| Run order | First display gap | Longest repeat display gap | First full waveform | First headphone buffer |
| --- | ---: | ---: | ---: | ---: |
| Partly open first | 35.78 to 30.98 | 38.17 to 24.17 | 76.58 to 61.89 | 33.72 to 18.24 |
| Expanded first | 27.42 to 24.58 | 37.52 to 26.89 | 72.86 to 55.67 | 23.85 to 26.19 |

The expanded start shortened the worst repeat display gap by 14.01 and 10.63 ms. All 16 loads opened the exact source and restored 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 4,102,656 stereo frames with zero streaming faults. Fourteen early headphone buffers missed the limit. Both buffers that met it came from the expanded-first run.

The two starts also differ in browser geometry and deck visibility. The timing comparison includes those effects.

## Expanded slider profile

The expanded slider trace used main thread 8610024. Selection reached first host layout in 9.36 to 11.77 ms. SwiftUI graph work appeared in 39 of 40 running samples in that interval. Layout return to first callback took 1.59 to 3.18 ms. The main thread received the prepared source 0.83 to 1.64 ms after the worker finished.

The expanded profile also restored the full preparation and matched 1,013,248 peer stereo frames. It locates shorter waits from selection to layout, after layout and on receipt of the prepared source. Early cue timing, the reported freeze and A10X acceptance remain open.

The local evidence in `TestBuilds/r1459` includes both executable digests, profiles, run settings and paired results.
