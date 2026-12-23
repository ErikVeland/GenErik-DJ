# R1482 · Locate the remaining delay when the decks resize

[R1481](r1481-partly-open-playlist-dismissal.md) keeps the drawn playlist selection at both browser heights. The partly open case still takes longer to reach the headphone cue. The latest replay uses that same selection policy in both cases and measures where the time goes.

## Matched playlist

The Release executable from `b4e370f9` matches the application and test source at `926623a0`. Each offline process walks 448 catalogue steps and opens the same 208-entry native Music playlist. It selects the same R1235 recording with the mounted Load slider. It runs one first load and three repeats. The peer plays a four-second loop. Both heights run first once with immediate Music replies and once with 100 ms replies.

The cue falls due 4 ms after input. The software renderer uses 512-frame blocks and the 16.67 ms cue deadline. The replay verified the retained selection after every load.

Each cell gives the partly open value followed by the expanded value in milliseconds. The cue columns report the first change in the headphone signal.

| Music reply and order | First host layout starts | First host layout CPU | First cue signal | Worst repeat cue signal | First full loaded waveform |
| --- | ---: | ---: | ---: | ---: | ---: |
| Held, partly open first | 36.31 → 17.52 | 4.42 → 3.58 | 52.90 → 34.79 | 54.78 → 37.49 | 126.84 → 137.58 |
| Held, expanded first | 40.09 → 18.37 | 5.12 → 4.05 | 54.22 → 32.24 | 44.84 → 38.19 | 130.70 → 123.50 |
| Immediate, expanded first | 32.82 → 22.47 | 4.95 → 4.14 | 53.66 → 34.70 | 48.59 → 35.68 | 95.52 → 81.12 |
| Immediate, partly open first | 19.67 → 21.57 | 3.28 → 5.00 | 35.88 → 34.49 | 52.16 → 37.61 | 77.40 → 83.08 |

The held first-load difference grew before the first host layout started. The first host layout itself used about 0.8 to 1.1 ms more CPU at the partly open height. The expanded browser served the first cue sooner in all four pairs. The loaded waveform timing changed direction between runs.

The worker requested Music within 2.81 ms in every load. The held replies arrived 101.15 to 104.27 ms after selection. These replies arrived after the first cue handler at either height.

Before selection, the replay moves the browser from its expanded position to the test height and requests host layout. That step took 21.93 to 50.58 ms when it reduced the browser height. It took 0.03 to 1.72 ms when the browser stayed expanded. No track load had started. The step reduces the deck layout height. Dismissal restores full height.

All 32 unprofiled loads restored the exact source and preparation. The peer matched 8,504,320 stereo frames with zero streaming faults. All early cues missed their deadline.

## CPU samples

Time Profiler captured one held-reply process at each height. The replay signposts align the early layout and cue intervals with the trace clock. The sample count excludes 0.5 ms at both ends of each interval. A stack can count in more than one group.

| Interval and sampled stack | Partly open | Expanded |
| --- | ---: | ---: |
| Change the browser position before selection, SwiftUI graph flush | 1,087 / 1,341 | No samples |
| Selection to first host layout, SwiftUI graph flush | 716 / 767 | 503 / 527 |
| First host layout, Core Animation commit | 164 / 164 | 123 / 123 |
| First host layout return to cue handler, Core Animation commit | 170 / 170 | 62 / 62 |
| Source return to full loaded drawing, SwiftUI graph flush | 366 / 400 | 504 / 571 |

The resize step before selection took 23.72 to 43.72 ms in the partly open trace. All four expanded intervals were shorter than the sample boundary margin. The partly open resize had 313 running samples with scroll view work. At least 224 included SwiftUI scroll content sizing. A few stacks included the performance dock. The view responsible for the remaining scroll sizing remains unidentified.

Both heights did separate graph work after the source returned. The early resize and the loaded waveform mount are separate opportunities to reduce main-thread work.

The eight profiled loads matched another 2,115,584 peer stereo frames. The expanded trace recorded an 18.10 ms gap between software render callbacks. Seven of the eight profiled cues missed the deadline. The reported freeze, cue deadline and physical A10X acceptance remain open. `TestBuilds/r1482` holds the executable digest, settings, profiles, logs and phase analysis.
