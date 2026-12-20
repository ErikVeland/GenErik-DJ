# R1194 · Isolate playback refresh during a load

The [early cue trace](r1191-early-cue.md) showed the playing waveform and the incoming deck updating together. The headphone button and the loader both request playback snapshots. The Mac tested whether these two requests delayed feedback.

## Compare four paths

One trial updated only the mixer display at the cue. Another skipped the extra refresh on entry to the loader. The third combined these changes. The control kept both calls. All four paths kept the timed playback updates.

Each path used 24 selections of the same [64-minute recording](r1190-cue-response.md). The other deck played a four-second loop. The test scheduled a cue 4 ms after selection. The highlighted row and the saved ID used initial update delays of 9, 17 and 33 ms. The test rotated the order of the four paths.

| Path | Median after handler (ms) | Median total (ms) | Worst total (ms) | Over 16.67 ms |
| --- | ---: | ---: | ---: | ---: |
| Control | 5.00 | 15.32 | 22.34 | 11 |
| Mixer update at cue | 5.27 | 15.83 | 24.49 | 11 |
| Skip loader refresh | 5.11 | 16.20 | 23.26 | 11 |
| Both changes | 5.97 | 18.49 | 22.52 | 16 |

The trials did not reduce the slow cue count. The Mac removed the probe and restored the app source. Eight focused checks passed.

## Repeat each route 64 times

Median layout CPU time rose from 9.30 ms on the first selection to 14.86 ms on the fourth. The longer comparison used the original calls and a 17 ms delay before the first playback update. Each route ran twice, in reverse order on the second run.

The table shows median input to SwiftUI in ms. Each group covers 16 consecutive selections.

| Route | First 16 | Last 16 |
| --- | ---: | ---: |
| Highlighted row, first run | 16.93 | 17.89 |
| Saved ID, first run | 14.63 | 18.01 |
| Saved ID, second run | 15.99 | 15.92 |
| Highlighted row, second run | 16.40 | 16.78 |

The larger increase on the saved ID did not repeat. The results cannot establish a steady slowdown or rule one out over a full set.

Of 256 early responses, 138 exceeded 16.67 ms. First layout CPU time correlated with response time (r = 0.96). The test forces layout on the same thread that handles the scheduled cue. These timings include that wait. They cannot identify a single expensive view.

| Time in ms | Median | Worst |
| --- | ---: | ---: |
| CPU time for first layout | 12.43 | 19.61 |
| Input to handler | 11.52 | 19.79 |
| Handler to SwiftUI | 5.12 | 7.77 |
| Input to SwiftUI | 16.91 | 25.82 |
| Queue gap | 15.68 | 23.31 |
| Pending mount | 7 | 14 |
| Opening return | 15 | 23 |
| Transport commit | 40.87 | 50.20 |

All 256 cues reached SwiftUI before commit. The queue gap exceeded 16.67 ms on 96 loads. Both sets of runs retained the loop, 168 aligned sections and eight suggested cues. The offline renderer reported zero missing frames, read misses and I/O errors. Each run released the stream buffers.

## Evidence and limits

The Mac used `1b9e77765` and the private files in `TestBuilds/r1194`. See `probe.patch`, `measure.py`, `measure.txt` and `A-segments.txt` for the four paths.

The regular runs used the empty `regular.patch`. See `regular.log`, `Drift-segments.txt`, `Reverse-segments.txt`, `trend.py`, `trend.csv` and `trend.txt`.

Isolate the first layout before the cue handler. Verify both displays, physical touch response, first playable audio and audible continuity on the A10X after the hold. The old 13-second delay and the eight-hour set remain open.
