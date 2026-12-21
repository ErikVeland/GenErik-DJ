# R1271 · Reduce work on each arrangement cue refresh

The deck refreshes its arrangement readout as the playhead moves. On the retained 64-minute mix, it calculated beat distance, timing and labels for future cues that the readout discarded. The revised code checks the cue frame and priority before it calculates display values. It builds the active ribbon from the selected landmark.

## Cue readouts

The optimised Mac test used the saved arrangement with 168 sections and the beat grid from the private mix. All 4,626 readouts matched the control. The comparison covered section boundaries, active ribbons, forward and reverse playback, and Slip with an unresolved grid.

All 16 focused tests passed. The new case checks an accepted cue one frame after an estimate and overlapping mix and vocal ribbons. It also checks that reverse playback keeps the vocal ribbon.

Each timing sample ran 128 cue refreshes and divided its duration by 128. The table gives the median and worst sample across 160 batches at each position. Both versions used the same input frames.

| Playhead position | Control median | Revised median | Control worst | Revised worst |
| --- | ---: | ---: | ---: | ---: |
| Opening | 19.07 µs | 1.14 µs | 19.97 µs | 1.31 µs |
| Middle | 9.55 µs | 1.27 µs | 10.39 µs | 1.38 µs |
| Closing | 1.15 µs | 1.14 µs | 1.31 µs | 1.28 µs |

## Load replay

The Mac loaded the same mix with the peer loop running. Each process ran one first load and seven repeats. Both versions ran first once with the browser closed and once with it expanded. The immediate source runs requested a cue at 4 ms. With a 100 ms source delay, the runs requested cues at 106, 109, 112 or 115 ms.

| Measure | Immediate control | Immediate revised | Held control | Held revised |
| --- | ---: | ---: | ---: | ---: |
| Worst first gap through saved writes | 23.94 ms | 23.06 ms | 24.11 ms | 21.20 ms |
| Worst repeat gap through saved writes | 16.73 ms | 16.42 ms | 19.84 ms | 18.63 ms |
| Repeat gaps over 16.67 ms through saved writes | 1/28 | 0/28 | 8/28 | 10/28 |
| Worst simulated cue response | 15.99 ms | 13.71 ms | 16.00 ms | 15.77 ms |

All 128 loads kept the peer loop, full waveform, 168 sections and eight saved cues. The offline renderer reported zero read misses, missing frames and I/O errors. Each simulated cue met 16.67 ms. The revised held-source repeats had more queue gaps over the limit. All eight revised first loads had a gap over the limit through saved writes.

The revised version also passed six cold overview jumps. Four landed on the queued bar. Two kept their target and landed in the first render block after late preparation. All 385,536 compared stereo master frames matched the peer loop control. The headphone cue stayed audible in every checked block. [Cold overview procedure](r1270-retained-cold-stripe-replay.md)

## Scope

The paired replay still shows long first-load gaps. The original 13-second freeze remains open.

`TestBuilds/r1271` holds the logs, fixture and binary digests, and exact readout comparisons. The Mac used simulated gestures, an offscreen window and offline audio. Physical touch, audible output and the eight-hour set remain open on the A10X. The iPad hold continues.
