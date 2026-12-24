# R1539 · Profile browser dismissal before Music replies

The R1538 rechecks found a later first cue and more main-thread CPU work before the pending deck appeared. This check compares two browser heights while Music holds its reply for 100 ms. [R1538](r1538-complete-waveform-strips.md)

## Method

The Mac Release executable matches the application and replay source on `main` at `7d8ba0e7`. The cover-origin load fix at `2da70591` reached GitHub during profiling. These timings use the earlier executable.

Every run scrolls 448 catalogue steps and selects the same R1235 mix from a 208-entry playlist. The other deck plays a four-second loop. The mounted Load slider makes one first load and three repeats per run.

The partly open browser starts at 346 points and the expanded browser at 692. A partly open browser resizes both decks when it closes. The expanded browser reveals the decks at their existing height.

The replay schedules the mounted headphone button with a 4 ms delay just before slider release. The audio clock uses 512-frame blocks and the 16.67 ms cue limit. Both heights run in each order. Separate runs use high-frequency Time Profiler and replay signposts to locate the work.

## Replay without Instruments

Each cell gives the first load and slowest repeat in milliseconds. The cue handler and changed signal use the scheduled cue time. Time to layout starts at selection.

| Run order and browser | CPU to pending mount | Time to first host layout | Cue handler | Changed headphone signal | Full loaded waveform |
| --- | ---: | ---: | ---: | ---: | ---: |
| A, partly open first | 14.70 / 23.56 | 16.36 / 27.25 | 19.56 / 36.24 | 22.92 / 45.74 | 127.55 / 115.84 |
| A, expanded second | 19.34 / 16.48 | 20.25 / 18.59 | 24.77 / 25.48 | 36.60 / 38.48 | 139.94 / 129.09 |
| B, expanded first | 12.89 / 17.42 | 13.64 / 19.43 | 15.61 / 28.23 | 25.14 / 35.55 | 124.22 / 127.40 |
| B, partly open second | 23.59 / 22.87 | 26.07 / 26.97 | 32.72 / 36.42 | 39.63 / 50.73 | 118.60 / 118.15 |

The expanded browser reduced the longest repeat wait for first layout by 7.54 to 8.66 ms. The longest repeat display gap fell by 8.03 to 8.94 ms. The slowest repeat cue arrived 7.26 to 15.18 ms sooner. The first cue changed direction with run order. The expanded browser mounted the full waveform later on the first load and slowest repeat in both orders.

Every cue changed the signal before Music replied. All 16 loads kept the playing deck sample-exact across 4,221,440 stereo frames. Every early cue exceeded 16.67 ms.

## Main-thread stacks

The profiles count running main-thread samples. Each interval excludes 0.5 ms at each end. A sample can match more than one stack category.

The expanded browser brought the first cue forward by 8.57 to 11.27 ms in the two profiled pairs. The slowest repeat cue arrived 5.59 to 10.85 ms sooner. The first-cue result without Instruments remains mixed.

| Interval and stack | Partly open, eight loads | Expanded, eight loads |
| --- | ---: | ---: |
| Selection to first layout, SwiftUI graph update | 1,705 / 1,828 | 1,237 / 1,304 |
| Selection to first layout, input dispatch | 149 / 1,828 | 149 / 1,304 |
| Selection to first layout, deck content within a graph update after input | 65 / 1,828 | 29 / 1,304 |
| Selection to first layout, browser detail within a graph update after input | 29 / 1,828 | 30 / 1,304 |
| First layout, Core Animation commit | 362 / 362 | 307 / 307 |
| Layout return to cue handler, Core Animation commit | 364 / 364 | 140 / 140 |
| Music resolution to full waveform, SwiftUI graph update | 766 / 854 | 1,030 / 1,152 |

Both run orders had more deck-content samples after input at the partly open height. Browser detail contributed similar counts at both heights. The largest differences appeared in the graph update before layout and the Core Animation commit after layout. The stacks leave the cause of individual view updates open.

The 16 profiled loads kept another 4,240,384 stereo frames sample-exact. All 32 loads restored 388,443 waveform bins, 168 sections and eight cues with zero stream faults. The longest software render interval was 17.34 ms with Instruments and 13.31 ms without it.

The early wait occurs before the source reply. Use the partly open layout and its first visual commit to test changes to the early cue path. The loaded waveform remains a separate timing measure. The reported freeze, physical A10X acceptance and eight-hour set remain open.

`TestBuilds/r1539` holds the verified binary reference, settings, logs, raw traces and stack summaries. The repository check reports the same ten historical archive links.
