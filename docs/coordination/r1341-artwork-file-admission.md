# R1341 Check artwork files before opening them

The R1340 Mac replay still missed the first headphone cue while the Mix source waited. This investigation profiled the same 64-minute R1235 mix and four-second peer loop. The first selection ran after 448 catalogue scroll steps. Both profiles held the source reply for 100 ms.

| First cue measure | Ordinary dismissal | Catalogue refresh |
| --- | ---: | ---: |
| Deadline to main-thread handler | 9.80 ms | 23.88 ms |
| Running main-thread samples during the wait | 9 | 23 |
| Samples in SwiftUI graph, host layout or Core Animation | 9 | 23 |

The counts omit half a millisecond at each end. The samples can overlap across categories. Both handlers started before the source reply. The capture puts the first cue delay on the main thread. The original 13.23-second A10X stall still lacks a matching trace.

The profiles also recorded 2,368 and 2,378 ImageIO errors for missing prepared covers. The saved library has 4,696 distinct prepared cover names. The transfer has no files at those paths. The Mac also tried to open saved `ipod-library` artwork URLs as audio assets.

The artwork worker now checks local paths before ImageIO opens prepared covers or AVFoundation reads embedded art. The Mac skips saved Music asset URLs that require iOS. On iPad the worker can still open Music asset URLs. The worker tries the next source when a file is missing. An artwork miss remains eligible for retry if the file appears later.

## Artwork verification

Eight focused Mac tests passed. They checked retry when a file appears, fallback to embedded art, cache reuse and cancellation. One test used a 4,082,017-byte embedded cover from the verified R1235 audio. A syntax check passed with the iOS SDK.

| Framework reports in the two profiled replays | Control | Trial |
| --- | ---: | ---: |
| ImageIO opens of missing prepared covers | 4,746 | 0 |
| URL loader errors for unsupported URLs | 7,216 | 0 |

All 16 profiled loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 4,079,616 frames against the independent peer loop. The stream counters recorded zero read misses, missing frames and I/O errors.

## Cue timing without the profiler

Both versions ran first once with ordinary dismissal and once with an induced catalogue refresh. Each process used one first load and three repeats with the 100 ms source hold. Timing includes the wait for the next audio buffer.

| Worst first or repeat cue | Control | Trial |
| --- | ---: | ---: |
| Ordinary, first | 22.43 ms | 22.47 ms |
| Ordinary, repeat | 24.66 ms | 25.94 ms |
| Catalogue refresh, first | 32.02 ms | 31.02 ms |
| Catalogue refresh, repeat | 25.72 ms | 24.98 ms |
| Cues over the 16.67 ms limit | 16 of 16 | 14 of 16 |

First native submission during the refresh improved in both orders. It fell from 21.59 to 20.17 ms and from 22.03 to 21.08 ms. Both ordinary first submissions met 16.67 ms in each version. One took longer and the other took less time. In the trial profiles, all 13 ordinary and all 19 refresh samples during the first handler wait still contained graph or layer work.

All 32 loads matched the audio and saved preparation checks. The master matched 8,077,824 stereo frames against the independent reference. The stream counters recorded zero read misses, missing frames and I/O errors. Three focused Release tests also passed.

Keep the artwork checks to avoid failed framework opens. The cue timings still vary and the worst ordinary repeat increased. The real A10X freeze, visible touch response and eight-hour acceptance remain open. `TestBuilds/r1341` holds both source versions, private input digests, profiles and paired logs.
