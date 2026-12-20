# R1197 · Separate the selected song from the load command

## Keep the original recommendation request

The [tablet replay](r1196-tablet-history.md) cancels the recommendation request when the browser closes. Moving the request to a separate view modifier lowered the worst cue time from 24.95 to 22.68 ms. It increased the number of cues above 16.67 ms from 49 to 52 in 96 loads. Long queue gaps increased from 42 to 48. The app keeps the previous code.

## Control the selection independently

The Mac test now accepts `TDJ_MIX_REPLAY_HIGHLIGHT=1` or `0`. Without this setting it selects a row only for the detail command. The test checks the selection before the load and checks that dismissal clears it. It sends the command directly. A physical drag still needs a device test.

Each combination ran 24 times in each order. The Mac used the same 64-minute recording, tablet history, four-second loop and full library. The cue was due 4 ms after the command. The first playback update had a 17 ms delay.

| Load command | Row selected | Median layout CPU in ms | Median cue to SwiftUI in ms | Worst in ms | Cues above 16.67 ms out of 48 |
| --- | --- | ---: | ---: | ---: | ---: |
| Detail | Yes | 11.70 | 14.87 | 20.25 | 14 |
| Detail | No | 12.84 | 17.28 | 22.48 | 25 |
| Saved ID | Yes | 14.51 | 18.65 | 23.07 | 37 |
| Saved ID | No | 12.03 | 16.84 | 22.39 | 25 |

Clearing the selection alone cannot explain the delay. With a selected row, 51 of 96 cues exceeded 16.67 ms. Without a selection, 50 of 96 did. The direction changed between commands. Each combination used a separate process. Alternate the commands within the same process to check this difference.

The worst delay before the cue handler was 18.03 ms. The longest additional wait for SwiftUI was 7.29 ms. Of 192 queue gaps, 81 exceeded 16.67 ms. The longest was 21.71 ms. Pending mount took up to 14 ms, opening up to 21 ms and transport commit up to 46.64 ms.

All 192 loads retained 168 sections, eight suggested cues and the playing loop. The offline renderer reported zero missing frames, read misses and I/O errors. All runs released the stream buffers. The Mac cannot verify display gaps, physical touch or sound on the A10X. The iPad remains on hold.

## Evidence

The private Mac files in `TestBuilds/r1197` use `9bb1260b9` and the patches beside the logs. Both `isolated.log` and `selection.log` passed 18 tests. See `tablet.txt` for the rejected trial. See `Marked.txt`, `Clear.txt`, `All.txt` and the eight replay logs for the restored app.
