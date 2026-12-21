# R1307 · Isolate hotcue row work after transport commit

The [overview worker trial](r1306-overview-worker-window.md) shortened Canvas work. The first cue still missed its deadline. The [main-thread profiles](r1304-commit-relative-cue-replay.md) also sampled host layout, Core Animation layer commits and glyph drawing during the wait.

## Open and closed pad rows

Both settings ran in the same Release binary. The private R1235 mix loaded on A while B played a four-second loop. Each process walked 448 catalogue steps, refreshed the catalogue during load and made one first load and three repeats. The cue on B was due 18 ms after each transport commit. The pair order alternated for immediate source replies and replies held for 100 ms.

| Worst time | Pads open | Pads closed |
| --- | ---: | ---: |
| Immediate first cue | 18.13 ms | 8.40 ms |
| Immediate first queue gap ending after commit | 17.10 ms | 17.69 ms |
| Held first cue | 19.69 ms | 8.46 ms |
| Held first queue gap ending after commit | 21.52 ms | 11.11 ms |

All four first cues exceeded 16.67 ms with the pads open. All four met the deadline with the pads closed. Host layout occupied 3.28 to 4.04 ms of the handler wait with the pads open. With the pads closed, the handler ran before the next host layout began in all four first loads. All repeat cues met 16.67 ms in both settings.

Closing the pads gives the row’s space to the detail waveform and hides its cue markers. Both settings keep the same saved cue bank. The next comparison keeps the row height and waveform cue markers.

## Keep the same waveform and row geometry

A separate Release diagnostic kept the pad toggle on in all three modes. The normal row drew its background and text and kept its touch views. The transparent-label row set only the saved pad numbers and names to zero opacity. It retained their layout and the original pad controls. The spacer omitted the entire row view and occupied the same height. The detail waveform, both sets of waveform cue markers and the saved cue bank followed the same path in all three modes.

| Worst first-load measure | Normal row | Transparent labels | Same-height spacer |
| --- | ---: | ---: | ---: |
| Immediate cue response | 19.21 ms | 19.10 ms | 10.64 ms |
| Immediate queue gap ending after commit | 19.09 ms | 19.46 ms | 12.61 ms |
| Held cue response | 18.62 ms | 16.11 ms | 11.95 ms |
| Held queue gap ending after commit | 20.18 ms | 19.31 ms | 12.13 ms |

All four normal first cues exceeded 16.67 ms. Both held first cues met the deadline with transparent labels. Both immediate first cues stayed late. All four first cues with the spacer met the deadline. All 36 repeat cues met the deadline across the three modes.

The normal row overlapped the handler wait with 3.52 to 4.14 ms of host layout. The transparent-label row overlapped it with 3.74 to 3.96 ms. The spacer overlapped it with 0.43 ms in one first load and zero in the other three.

## Where the main thread spent the wait

Three separate held-source Time Profiler runs used the same diagnostic binary. The normal row ran on main thread 5418718, the transparent-label row on 5420746 and the spacer on 5422756. The counts below cover running samples between the cue deadline and handler entry, excluding 0.5 ms at each endpoint. A sample can count in more than one row.

| Measure | Normal row | Transparent labels | Same-height spacer |
| --- | ---: | ---: | ---: |
| Handler wait | 9.00 ms | 7.73 ms | 2.47 ms |
| Main-thread samples | 5 | 6 | 1 |
| Samples with host layout | 3 | 3 | 0 |
| Samples with a Core Animation commit | 5 | 6 | 1 |
| Samples with glyph or text work | 1 | 1 | 1 |

Published cue responses took 16.76, 14.76 and 9.52 ms. The profiles still found layout and layer work between 12 and 30 ms after commit in every mode. Omitting the row moved the handler ahead of part of that work. Setting the pad text to zero opacity left host layout in the handler wait. The sampled glyph work does not identify a particular label.

The matched-height tests isolate the mounted row as a contributor to the late first cue. Keep the pad row in the app. Investigate its first layout and control mounting while preserving each pad’s touch ownership and availability.

## Verification scope

All 92 private Mac loads kept the original file opening, four-second peer loop, 388,443 waveform bins, 168 sections and eight saved cues. The offline renderer reported zero read misses, missing frames and I/O errors. Four focused Release cue timing and load stage tests passed. The repository check found the same ten broken links in the historical Traktor notes.

The Mac used simulated input and an offscreen window. The reported freeze and eight-hour physical A10X acceptance remain open. `TestBuilds/r1307` holds the diagnostic patch, binary and fixture digests, timed runs and three Time Profiler captures.
