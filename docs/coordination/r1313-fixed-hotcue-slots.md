# R1313 · Compare a fixed hotcue slot list

The [R1310 trace](r1310-held-pad-surface-cost.md) sampled dynamic SwiftUI list work before the first cue deadline, including when the pad touch surfaces were absent. The stack showed SwiftUI list frames without a row name. This trial changes the eight hotcue slots from a dynamic list to a fixed list. Each slot uses the existing label, button action and held-contact handler.

## Matched Release replay

Fresh Mac processes loaded the private R1235 64-minute mix while the other deck played a four-second loop. Each process walked 448 catalogue steps, refreshed the catalogue during loading and made one first load and three repeats. The cue was due 18 ms after each transport commit. The comparison alternated build order for immediate replies and replies held for 100 ms.

| Worst first-load time | Dynamic list | Fixed list |
| --- | ---: | ---: |
| Immediate cue response | 20.34 ms | 20.87 ms |
| Immediate pre-commit queue gap | 28.13 ms | 26.38 ms |
| Immediate queue gap ending after commit | 21.15 ms | 21.52 ms |
| Held cue response | 18.90 ms | 18.18 ms |
| Held pre-commit queue gap | 27.38 ms | 29.92 ms |
| Held queue gap ending after commit | 18.08 ms | 17.06 ms |

Both immediate first cues took longer with the fixed list. Both held first cues exceeded 16.67 ms. One held first cue in the dynamic list met the deadline. The longest held gap before commit grew by 2.54 ms. All 24 repeat cues met the deadline. Keep the dynamic list.

The first provider requests reached a worker 0.26 to 0.38 ms after selection. The pending view mounted on the main thread at 16.15 to 18.20 ms.

## First-load profiles

Two separate immediate-source profiles recorded main threads 5510976 and 5513037. The first cue took 23.07 ms with the dynamic list and 18.43 ms with the fixed list. Both exceeded 16.67 ms. The counts below cover the wait from the cue deadline to the handler, excluding 0.5 ms at each end. Sample categories can overlap.

| Main-thread samples | Dynamic list | Fixed list |
| --- | ---: | ---: |
| Running | 13 | 10 |
| Dynamic list work | 1 | 0 |
| Host layout | 4 | 4 |
| Core Animation commit | 9 | 10 |
| Layer display | 5 | 5 |
| Glyph or text work | 3 | 3 |

The fixed list still had a dynamic-list sample in the wider 12 to 30 ms window after commit. Host layout and layer display still occupied the cue wait.

## Verification scope

All 32 timed loads and eight profiled loads retained the source opening, four-second peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Four focused Release cue timing and load stage tests passed.

Both layouts passed six focused Mac tests with 27 cases each. The tests covered empty deck geometry, pending pad visibility, held-contact cancellation, cue release and stored-loop playback. All 16 pad renders matched byte for byte. They cover saved, empty, delete and pending states on each deck at 900 × 56 and 366 × 40 points. The repository check found the same ten broken links in the historical Traktor notes.

The Mac used simulated input and an offscreen window. The reported freeze and the eight-hour physical A10X acceptance remain open. `TestBuilds/r1313` holds the trial patch, fixture and binary digests, replay logs, Instruments traces and pad renders.
