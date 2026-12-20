# R1211 · Measure the first layout after selection

The app keeps the original waveform drawing code. The test now checks twelve starting positions. They include the full left margin and both adjacent floating point values at a pixel boundary. One viewport ends in a filled pixel.

## Locate the work

The Mac sampled the main thread during the first layout after selection. Of 424 samples in this interval, 320 included a SwiftUI transaction flush. The waveform view appeared in 39 samples. Sixteen included the silhouette path and 13 included the waveform layers. A sample can include more than one call. The timed runs excluded this probe.

The trial skipped empty pixels before the file start. It also wrote the two sides of each filled path in one pass. The optimised Mac helper matched all 420 paths. At 2,732 columns, median CPU time for the opening fell from 33.74 to 30.95 microseconds. Near the end it rose from 15.16 to 15.38 microseconds.

Fourteen focused tests passed on each version. All 16 direct renders matched. Eight hosted images differed by at most two colour steps in 255.

## Compare the complete load

The [Mac replay](r1208-pending-header.md) loaded the same 64-minute mix 192 times per version. The pads stayed open on A. Deck B played a four-second loop. A synthetic headphone cue fell due on B 4 ms after selection.

| Mac measure | Original median | Trial median | Original worst | Trial worst |
| --- | ---: | ---: | ---: | ---: |
| First layout CPU time | 13.02 ms | 15.19 ms | 18.94 ms | 20.85 ms |
| Cue due to SwiftUI callback | 12.77 ms | 14.97 ms | 18.89 ms | 20.61 ms |
| Main queue gap | 15.97 ms | 17.96 ms | 21.93 ms | 23.70 ms |
| Pending view mounted | 8 ms | 10 ms | 12 ms | 14 ms |
| Source open | 15 ms | 17.50 ms | 21 ms | 23 ms |
| Transport commit | 45.00 ms | 44.24 ms | 56.14 ms | 54.76 ms |

Cue responses over 16.67 ms rose from 22 to 29. Long queue gaps rose from 85 to 134. Of these, 83 and 132 began at selection.

The first 96 pairs had 37 long gaps on the original code and 61 on the trial. The other 96 pairs reversed the order and had 48 and 73. Command time also varied between runs. The faster drawing did not speed up the replay.

All 384 loads kept the loop, 168 sections and eight suggested cues. The offline renderer reported zero missing frames, read misses and I/O errors. It released the stream buffers. The Mac cannot establish physical response, display timing or audible output on A10X.

Private evidence in `TestBuilds/r1211` includes source f5b527d6e, test changes in `edges.patch`, the trial in `final.patch` and the separate profile. The original drawing code passed the three boundary checks again after the trial.
