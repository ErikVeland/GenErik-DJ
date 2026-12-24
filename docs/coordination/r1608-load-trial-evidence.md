# R1608 · Keep the load changes that reduced work

Several trials reduced activity in one callback and made the next visible event slower. Deferring deck expansion added a layout pass. Removing two outer deck evaluations still delayed the slowest repeat Cue in both test orders. Extending playlist selection retention to Songs made both first-load checks slower. Keep these results with their original workloads. [R1496](r1496-frame-aligned-deck-resize.md) · [R1602](r1602-cache-hit-layout-profile.md) · [R1604](r1604-clipped-songs-selection.md)

The supported baseline keeps playlist selection retention, skips equal waveform layer writes and reuses verified waveform data. The loop return cache increased exact viewport reuse from 129 to 179 of 396 private cases. It kept the 8 MiB limit and exact pixels. The cache timings establish a waveform reuse gain. Cue remained over the limit. [R1600](r1600-verified-load-work.md) · [R1607](r1607-visible-loop-cache-priority.md)

## Trace on the retained baseline

Three Mac recordings used the archived Release test executable from `a39cafcd`. Each loaded the authorised 64-minute R1235 mix four times while the peer deck played its four-second loop. The open playlist, 100 ms Music hold and 512-frame software render matched across both browser heights. All 12 loads restored the full saved waveform, 168 sections and eight cues. The peer matched 3,370,496 stereo frames with zero stream faults.

The Instruments SwiftUI template reported no SwiftUI data in the two attached runs or the launch recording. The two attached runs retained main-thread CPU samples and Cue signposts. Use the samples for attribution. The dismissal callback took 3.75 to 4.99 ms during those recordings. The same executable took 0.04 to 0.11 ms in the corresponding unprofiled runs.

| Browser at load | Loads | Close return to first layout | Samples with SwiftUI graph work | Samples with waveform code |
| --- | ---: | ---: | ---: | ---: |
| Partly open | 4 | 17.84 to 21.11 ms | 720 of 744 | 7 of 744 |
| Expanded | 4 | 10.15 to 15.35 ms | 473 of 492 | 1 of 492 |

The sample check trims 0.3 ms from both ends of each interval. Dynamic view body rules appeared most often among named SwiftUI rules. The stacks leave the source of most individual view invalidations unresolved. After the first layout, all 527 running samples before the Cue handler included Core Animation work. The expanded path also missed the Cue limit.

## Criteria for the next change

- Use the retained playlist, Songs and waveform paths as the control. Limit each trial to one change.
- Identify the repeated operation, its owner and its cost before changing code. Use the partly open and expanded paths to isolate resize work. Stop profiling with this template on this toolchain because it produced no view records.
- Check removal of the operation before running the matched R1235 pairs. Use unprofiled first-load and slowest-repeat timings for Cue, display, waveform and transport. Keep the existing 16.67 ms limit, exact peer audio, saved preparation and waveform pixels.

`TestBuilds/r1608` retains the trace exports, clock-aligned sample counts and replay checks. The original iPad freeze, A10X touch response and eight-hour set remain open.
