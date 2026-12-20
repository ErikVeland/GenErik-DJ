# R1148 · Mix lookup after transport commit

The [Mac profile](r1147-cue-response.md) showed the model searching every saved track on the main actor after each mix load. The search ran even when the app had no first-minute results. The model now checks for an empty hint list first. If the list has entries, the model uses the prepared track index.

Ten focused checks passed before and after the change. A test supplied a result for a different Music ID, then a matching tempo and key. The model applied the matching result once. A second hint could not overwrite the grid. The stored grid and key survived reopening.

The Mac replay used the tablet panel policy with the same saved catalogue, 64-minute mix and four-second peer loop. Each row covers 30 selections per version. The later interval includes a gap that starts before transport commit and ends after it.

| Main queue interval ending after commit | Median before | Median after | Worst before | Worst after |
| --- | ---: | ---: | ---: | ---: |
| Without cue input | 16.18 ms | 11.43 ms | 22.08 ms | 17.44 ms |
| With cue input | 14.98 ms | 11.41 ms | 17.93 ms | 17.77 ms |

All 60 cue actions reached SwiftUI before commit. Worst response increased from 26.56 to 28.19 ms. The search runs later. It cannot explain the [1.73 s interruption](r1147-cue-response.md#separate-sampler-run) before transport submission.

## A saved first-minute result

Set `TDJ_MIX_REPLAY_HINTS=1` in the Mac replay to give both test source IDs a synthetic 124 BPM grid and key. The test checks adoption. This setup exercises the write path. The saved catalogue alone does not establish whether the iPad had such a hint.

Two six-load runs used these hints. The first two commits took 73.27 and 68.79 ms before the lookup change. The waits for outstanding writes were 917.58 and 832.86 ms. After the change the first commits took 70.05 and 62.44 ms. The waits were still 851.72 and 901.99 ms. Applying a hint calls the full preparation save. Test this separately from main queue response.

All six runs matched the openings and kept the loop active. Each reported zero read misses, missing frames and I/O errors and released the stream allocation. Verify both displays, touch and the audio outputs on the A10X after the hold.

See `TestBuilds/r1148` for the source, patches, `beforeHint.log`, `indexed.log`, `before.txt`, `after.txt`, `hints.txt` and the individual `tablet` logs.
