# R1206 · Stop background analysis during a buffer

The decoder checked for cancellation before each read. If cancellation came just after that check, the worker could process all 32,768 frames twice before stopping. It now checks every 1,024 frames in each pass. Channel selection still uses the whole buffer. The spectrum analyser crosses each frequency boundary once as it reads the bins in order.

## Measured cancellation

The Mac test paused the worker after a check, cancelled the task and timed its return after release. Each result covers six runs on the same clock recording. The second stop was halfway through the sample pass. The original decoder had no check there.

| Stop point | Original median | Original worst | New median | New worst |
| --- | ---: | ---: | ---: | ---: |
| Full analysis, first read | 277.06 ms | 320.52 ms | 3.23 ms | 3.81 ms |
| Waveform only, first read | 98.53 ms | 110.33 ms | 0.36 ms | 0.48 ms |
| Full analysis, sample pass | No check | No check | 8.72 ms | 9.44 ms |
| Waveform only, sample pass | No check | No check | 1.91 ms | 2.01 ms |

All 12 original runs completed the first buffer after cancellation. All 24 new runs stopped before completion and accepted the next job. Nine focused Mac tests passed.

## Uninterrupted analysis

The Mac debug profile used two clock recordings and a stereo tone. Full decoding used 15.61 and 17.88 seconds of worker CPU time in the two original runs. It used 11.88 seconds with both changes. Waveform decoding used 5.14 and 5.71 seconds before and 5.76 seconds after.

The longest interval between checks fell from 377.17 to 20.87 ms for full analysis. Two of 3,525 intervals still exceeded 16.67 ms. These times measure the worker. A file read or transform can still delay cancellation.

All six waveforms matched. Repeated analysis of the pickup recording changed the tempo and anchor by small fractions even with the original code. Check whether these differences prevent reuse of a saved arrangement.

Private evidence in `TestBuilds/r1206` includes the source revisions, patches, failed controls, profiles, decoded results, `stops.txt`, `metrics.txt` and `final.log`. The gig hold continues. The A10X still needs a timed load with analysis in progress, both displays, touch and audible output.
