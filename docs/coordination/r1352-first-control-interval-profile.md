# R1352 Profile the first control interval

The staged waveform trial moved the full draw past the first queue callback. Three of four first callbacks still took longer. This profile examines the main-thread work before that callback. [Staged publication comparison](r1351-waveform-publication-after-mount.md)

## Capture

The Mac uses the saved R1351 executable. Two pairs compare its current and staged paths with immediate Music replies. The second pair reverses the order. Each process walks 448 catalogue steps, loads the highlighted 64-minute mix once and repeats the load three times.

The other deck plays its four-second loop throughout. The cue deadline stays 4 ms after selection. A replay signpost puts the selection, cue and transport times on the Instruments clock. The profile divides the first callback interval at the pending view mount. It compares sampled stacks with the thread scheduler and the replay CPU timer.

## First loads

| Run | Pending view (ms) | First callback (ms) | Main CPU (ms) | Graph flush before mount | Layer commit after mount |
| --- | ---: | ---: | ---: | ---: | ---: |
| Staged, first pair | 13.82 | 20.04 | 20.00 | 13/13 | 5/5 |
| Current, first pair | 14.36 | 21.31 | 21.25 | 13/13 | 6/6 |
| Current, reversed pair | 13.29 | 19.17 | 19.13 | 12/12 | 5/5 |
| Staged, reversed pair | 12.59 | 19.61 | 19.56 | 12/12 | 5/5 |

The first callback took 1.28 ms less time in the first staged capture and 0.45 ms more in the second. The 11.03 ms increase from the earlier unprofiled pair did not recur. Publication occurred within 0.02 ms of the callback in both staged captures.

Graph flushes appeared in all 50 first-load running samples before mount. Stack sizing appeared in 13 of those samples and text layout in seven. After mount, all 21 samples contained a Core Animation commit. The AppKit hosting view appeared in 16. The sampling excludes 0.5 ms at each end of an interval.

The scheduler recorded at most 0.019 ms of preemption and 0.0395 ms blocked in a first interval. Running and interrupted time matched the replay CPU timer within 0.002 ms across all 16 loads. On repeats, all 107 samples before mount contained a graph flush. After mount, 78 of 88 contained a Core Animation commit.

## Audio and scope

All 16 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 4,002,304 peer frames. The stream reported zero read misses, missing frames and I/O errors. The first changed headphone buffer exceeded 16.67 ms in 14 of 16 loads. The longest software render interval was 27.67 ms in one profiled run.

The captures locate work on both sides of mount. The earlier 11.03 ms increase remains unexplained. The setup uses an offscreen Mac window. The reported freeze, physical touch response and eight-hour A10X acceptance remain open.

`TestBuilds/r1352` holds the raw captures, executable and fixture digests, scheduler exports and interval counts. The repository check reported the same ten historical broken links.
