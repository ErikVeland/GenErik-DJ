# R1379 Compare three browser positions at track load

[R1342](r1342-selection-layout-isolation.md) found a cue delay with the browser already closed. This comparison adds a partly open browser. It tests whether the delay increases when dismissal must uncover the decks or resize them.

The Mac replay loads the private R1235 64-minute mix with a four-second loop on the other deck. It uses the tablet panel policy and walks 448 catalogue steps with the browser expanded.

Before each direct Music load, the browser stays expanded, moves halfway down or closes. The replay verifies the browser extent and the available deck height before selection. It also checks that the panel reaches the closed stop after selection.

One Release executable runs all positions. Across three run orders, each position runs once in each slot. Each process makes one first load and three repeats. Headphone cues use a clocked 512-frame software buffer and retain the 16.67 ms limit.

## Unprofiled results

The cue fell due 4 ms after selection. Each timing cell gives the worst first load and the worst repeat, in that order. Callback and waveform times start at selection. The headphone time starts at the cue deadline.

| Browser at selection | Deck area | First main-queue callback | Full waveform | First changed headphone buffer | Late cues |
| --- | ---: | ---: | ---: | ---: | ---: |
| Closed | 692 pt | 26.64 / 31.16 ms | 72.19 / 54.26 ms | 27.58 / 32.63 ms | 12/12 |
| Partly open | 346 pt | 41.25 / 44.77 ms | 76.13 / 61.87 ms | 40.06 / 47.73 ms | 12/12 |
| Expanded | 0 pt | 26.59 / 28.62 ms | 67.13 / 54.62 ms | 32.79 / 29.76 ms | 12/12 |

Each partly open first load delayed the callback by 7.16 to 16.01 ms against the other positions in its run order. Every partly open repeat also took longer than the slowest repeat from either other position. The partly open first loads spent 33.55 to 40.89 ms of main-thread CPU before the callback. The source request went out within 0.45 ms in all positions.

In the expanded position, the tablet keeps both decks laid out at full height behind the browser. Dismissal from the partly open position increases the deck area from 346 to 692 points. This is the stronger Mac reproduction for work that occurs when the decks resize.

All 36 loads found the exact opening and showed 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 8,598,528 stereo frames against an independent render. The stream recorded zero read misses, missing frames and I/O errors.

The separate first-output check used one first load and one repeat from each position. The incoming mix reached the headphones in all six loads. The master matched the control render throughout. The four focused Mac tests and the iOS SDK source parse also passed.

## Main-thread samples

Two separate Time Profiler captures used the same executable and cue schedule. The first callback took 25.53 ms from the expanded browser and 39.76 ms from the partly open browser. The pending deck mounted 4.42 ms later in the partly open first load. The interval from mount to callback grew by another 9.81 ms.

Across four loads per capture, all 61 expanded and 76 partly open samples before mount show SwiftUI graph work. After mount, Core Animation commits appear in 33 of 39 expanded samples and 49 of 71 partly open samples. Layer allocation appears in 11 and 28 samples, respectively.

One partly open repeat took 27.23 ms. The other three loads took 39.76 to 46.14 ms. The sample counts locate the additional work across mount and the later display update. Exact view ownership still needs an isolated comparison.

All eight profiled loads passed the same audio and waveform checks. Keep the partly open position in the replay for deck resizing changes. The reported freeze, physical touch response and eight-hour A10X acceptance remain open.

`TestBuilds/r1379` holds the source patch, executable and fixture digests, run settings, traces and output logs. The logs include the sandboxed build that stopped at symbol generation. They also include the standalone launch that stopped at resource lookup.
