# R1203 · Keep the waveform steady when hotcue pads are open

The pending Music selection hid the old track and its pads. The waveform filled the empty row until the new pads appeared. At a deck height of 344 points, the preview gained 56 points and lost them again.

The pending deck now keeps the space for the row. It shows no previous pads and accepts no input in that space. The side panel uses the same height when it requests room. Empty decks and decks with closed pads keep their previous layout.

## Measure the rendered playhead

The red playhead spans the pending waveform. The Mac measured its height on decks A and B. Both cases with pads open missed the expected height by 56 points. The two cases with closed pads passed. After the change all four were within one point.

## Compare the same recording

The [previous Mac replay](r1200-cue-handoff.md) now accepts `TDJ_MIX_REPLAY_HOTCUES=1`. Both versions opened pads on deck A. Deck B played a four-second loop. The cue on B was due 4 ms after selecting the same 64-minute recording on A. The test alternated the command, row selection and previous cue state.

Each version ran 192 loads. The first and last 96 used the original code. The revised code ran in between. The Mac used tablet panels and tablet history with 6,036 tracks, 7,208 Music items and 69 playlists.

| Measure in ms | Original median | Revised median | Original worst | Revised worst |
| --- | ---: | ---: | ---: | ---: |
| First layout CPU time | 14.22 | 12.47 | 20.20 | 19.95 |
| Cue due to handler | 13.28 | 11.19 | 19.57 | 19.38 |
| Cue due to SwiftUI callback | 14.38 | 12.30 | 20.66 | 20.90 |
| Main queue gap | 18.58 | 15.59 | 23.72 | 23.61 |
| Transport commit | 50.63 | 44.95 | 61.29 | 61.04 |

The pending view mounted in a median 7 ms, down from 9 ms. The worst time fell from 14 to 12 ms. The median opening time fell from 17 to 15 ms. The worst opening took 23 ms on both versions.

Cue callbacks above 16.67 ms fell from 55 to 23. The 95th percentile fell from 18.69 to 18.13 ms. The slowest cue took 0.24 ms longer. Loads with a long main queue gap fell from 117 to 75. Of the 23 slow responses, 17 had a selected row.

The offline renderer reported zero missing frames, read misses and I/O errors. Every load kept the playing loop, 168 sections and eight cue suggestions. The replay released the stream buffers. Check touch, both displays, audible output and first playable audio on the A10X after the hold.

## Evidence

The private Mac files in `TestBuilds/r1203` use `c7ced151e` and the patches beside each log. See `before.log` for the height failures and `stable.log` for a missed reference in the panel size check. See `paired.txt`, the eight replay logs and `layout.log` for the final comparison.

The playing cue test failed in `verified.log` and `isolated.log`. The unchanged app reproduced the failure in `control.log`. A second test also expected the old Loop In rule. The core tests passed the [R1048 outside cue rule](tdj1-performance-2.0.md#live-hot-cue-after-the-two-deck-transition). Keep the two interface failures separate from the layout result.
