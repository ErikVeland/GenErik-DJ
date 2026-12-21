# R1279 · Reuse unchanged cue read-ahead requests

A performance save can ask the audio worker to warm the same saved cue positions again. The previous code allocated a new optional ticket for each request. It also woke the worker and released the earlier ticket for that deck load.

The trial reused a pending or ready ticket when its target ranges matched. Changed ranges and terminal tickets still triggered a request. Clearing the targets or retiring the deck load released its ticket. The streaming worker continued to service current playback ranges before optional ranges.

## Verification

The focused test called the same cue warming operation 65 times. It issued one ticket and matched all 32,768 rendered stereo frames against the reference. Changing a cue issued a new ticket. Clearing and restoring the cues issued another ticket. Native loading, cold cue recall and queued Play also passed.

The paired Mac replay uses the private 64-minute mix and four-second peer loop. Both builds run in each order. The early check uses a held source and a cue at 4 ms. The commit-window check uses both source timings and both browser states.

| Cue schedule | Worst first, control | Worst first, trial | Late first, control / trial | Late repeats, control / trial |
| --- | ---: | ---: | ---: | ---: |
| Held source, 4 ms | 12.42 ms | 20.83 ms | 0/2 · 1/2 | 9/16 · 12/16 |
| Held source, near commit | 22.79 ms | 21.67 ms | 2/4 · 1/4 | 0/32 · 0/32 |
| Immediate reply, near commit | 24.88 ms | 23.80 ms | 2/4 · 3/4 | 0/32 · 0/32 |

The slowest early trial cue reached SwiftUI at 24.73 ms after selection. The provider replied at 100.95 ms. The cue fell due in a 22.01 ms main-queue interval that began at selection.

The earlier held-source replay recorded 14 late repeats out of 16 with the browser expanded. It used the same control binary and settings. This replay recorded nine. [R1277](r1277-transport-window-cues.md)

All 180 paired loads kept the peer loop, 388,443 waveform bins, 168 sections and eight saved cues. The offline renderer reported zero read misses, missing frames and I/O errors. Six cold overview jumps matched 386,560 stereo master frames against the peer loop control. Four jumped on the queued bar. Two kept their target after late preparation.

## Single-binary check

The probe put one cue on the playing deck. It saved the same settings twice after each timed load. Each mode made four first loads and 32 repeats with a held source and the browser expanded. The probe switched reuse on or off and alternated the order.

The two saves issued 72 peer tickets across the control runs and zero with reuse.

| Measure | New tickets | Reuse |
| --- | ---: | ---: |
| Worst 4 ms cue response on first loads | 15.50 ms | 20.16 ms |
| First cues over 16.67 ms | 0/4 | 3/4 |
| Worst 4 ms cue response on repeats | 19.93 ms | 20.49 ms |
| Repeat cues over 16.67 ms | 21/32 | 20/32 |

Reuse gave a slower first cue in each of the four pairs. The worst first queue interval after commit fell from 24.18 to 19.70 ms. All 72 probe loads preserved the playing loop and reported zero audio read misses.

## Decision

Restore the original ticket behaviour. The trial stopped repeated requests. It increased the worst early first-load cue in both comparisons. Three focused tests passed after restoration.

The Mac used simulated input, an offscreen window and offline audio. The reported 13-second freeze and the eight-hour A10X test remain open. The iPad hold continues.

`TestBuilds/r1279` holds the trial patch, fixture digests, binary digests and paired logs. Its `probe` folder holds the temporary switch and the single-binary evidence.
