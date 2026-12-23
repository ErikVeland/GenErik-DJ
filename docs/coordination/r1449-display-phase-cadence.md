# R1449 · Measure display gaps in each Music load phase

The largest display interval across a Mac replay can come from a different phase than the track load. In nine archived control runs, the maximum fell before selection. Four fell before the catalogue walk, three fell during scrolling, and two overlapped the explicit browser positioning before the first load. [R1447](r1447-catalogue-clock-timeline.md) · [R1448](r1448-catalogue-row-layout.md)

## Main-thread scheduler trace

The offline R1235 replay used the saved 64-minute mix, 448 catalogue steps and a four-second peer loop. The same Release executable ran first once in each browser position. The recorder correlated four transport signposts per run with the replay clock. Thread Activity classified the intervals, and Time Profiler sampled the main thread while it ran.

| Browser and run order | Longest display interval | Main thread running | Phase with most overlap |
| --- | ---: | ---: | --- |
| Partly open, first | 57.78 ms | 55.54 ms | Positioning before the second load |
| Closed, second | 48.80 ms | 31.41 ms | Catalogue scrolling |
| Closed, first | 48.11 ms | 28.21 ms | Selection to commit, third load |
| Partly open, second | 48.45 ms | 39.24 ms | Positioning before the first load |

The 57.78 ms interval contained a 42.26 ms browser positioning call. Host layout appeared in 42 of 55 running samples. The largest gap in the closed-first run crossed selection. It included 10.89 ms of main-thread preemption.

In the second closed-browser run, the largest scroll display interval took 48.80 ms. The main thread ran for 31.41 ms and spent 17.04 ms blocked. The longest block was a 6.29 ms run-loop wait. Core Text font work accounted for two blocks of 2.11 ms and 1.59 ms within host layout. The reverse-order closed-browser run also recorded Core Text during two short blocks. These are Mac traces of catalogue layout and font drawing.

On the first load of all four runs, the source worker finished 7.90 to 15.39 ms before the main thread received its result. The main thread ran for 6.75 to 14.25 ms of that time. Each window contained a 0.92 to 0.97 ms synchronous RenderBox wait during a Core Animation commit. The four captures did not reproduce the 88.31 ms queue interval from R1447.

All 16 profiled loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer matched 3,966,976 stereo frames with zero streaming faults. Thirteen early headphone buffers exceeded the 16.67 ms limit.

## Display measurement in the replay

The optional catalogue timeline now reports the worst software display interval inside each load phase. It covers browser positioning, selection to transport commit, and commit to the end of writes. It ranks intervals by the time inside each phase and retains both callback times. Each report includes the phase bounds and whether the display clock covered the full phase.

The original session and catalogue maxima remain available. The phase measurements give a direct comparison for the path that a candidate changes. Two focused Swift tests checked intervals that cross a phase boundary. Two more offline R1235 replays checked all 24 phase windows against the replay clock.

| Browser at selection | Longest overlap during positioning | Longest overlap from selection to commit | Longest overlap from commit to writes | Longest interval across the session |
| --- | ---: | ---: | ---: | ---: |
| Partly open | 45.86 ms | 47.86 ms | 16.83 ms | 65.74 ms |
| Closed | 15.81 ms | 31.93 ms | 16.84 ms | 49.98 ms |

All eight loads reopened the full waveform and preparation. The peer matched 1,990,144 stereo frames with zero streaming faults. All eight early headphone buffers exceeded 16.67 ms. The trace uses an offscreen Mac view and software clocks. Physical display response, the reported freeze and eight-hour A10X acceptance remain open.

`TestBuilds/r1449` holds both source identities, the four Instruments traces, executable digests, replay logs and phase checks.
