# R1304 · Match replay cue deadlines after transport commit

In the R1303 comparison, two cues shared an 84 ms deadline after selection. One was due 18.60 ms after transport commit and the other was due 25.39 ms after commit. Both handlers started about 30 ms after commit. [Overview cue ordering trial](r1303-overview-cue-order.md)

The Mac test can now set `TDJ_MIX_REPLAY_CUE_AFTER_COMMIT_MS` with `TDJ_MIX_REPLAY_CUE=commitWindow`. This sets the offset on every load. The existing `TDJ_MIX_REPLAY_FIRST_COMMIT_CUE_MS` sets a deadline from selection for the first load. Use one override per run.

The replay arms before selection. The recorder sends the stage it stored when the active deck A load commits. The cue uses that timestamp to set its deadline. If the main queue runs the handler late, the response still includes the full delay from the requested deadline.

## Matched Release replay

Fresh Mac processes used the private 64-minute mix and a four-second peer loop. Each process walked 448 catalogue steps, refreshed the saved catalogue during loading and made one first load and three repeats. The operating system could keep its file cache between runs.

| Source reply | Cue due after commit | First handler wait | First cue response | Longest first queue gap ending after commit |
| --- | ---: | ---: | ---: | ---: |
| Immediate | 8 ms | 3.59 ms | 5.43 ms | 17.55 ms |
| Held for 100 ms | 8 ms | 2.05 ms | 4.13 ms | 21.16 ms |
| Immediate | 18 ms | 10.61 ms | 17.78 ms | 19.45 ms |
| Held for 100 ms | 18 ms | 9.96 ms | 17.47 ms | 19.57 ms |

Both 18 ms first cues exceeded 16.67 ms. SwiftUI reported the changes 35.78 and 35.47 ms after commit. Both 8 ms deadlines preceded the longest later queue interval. Those cues and all repeats in these four runs met the limit.

The selection-relative control kept its 84 ms first deadline and 48, 56 and 64 ms repeat deadlines. Its first cue fell 25.73 ms after commit and responded in 12.72 ms.

## Matched main-thread profiles

| Source reply | Cue due after commit | First handler wait | First cue response | Queue interval at deadline |
| --- | ---: | ---: | ---: | ---: |
| Immediate | 18 ms | 13.75 ms | 21.61 ms | 18.30 ms |
| Held for 100 ms | 18 ms | 13.57 ms | 21.68 ms | 21.98 ms |

All 22 running samples while those two handlers waited included SwiftUI graph, Core Animation or AppKit layout work. Eight included AppKit host layout. Each handler wait included one fallback waveform drawing sample. All 14 running samples from handler entry to cue observation included a SwiftUI graph flush.

The profile main thread IDs were 5348133 for the immediate reply and 5350352 for the held reply. The matched late cues point to the post-commit presentation work in both source conditions. The samples show where that work ran.

## Verification scope

All 24 commit-relative cues fell within 1 µs of the requested offset. The longest recorded time to arm a cue after commit was 11.83 µs. All 28 loads kept the source opening, four-second peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors.

Six focused Release tests passed. The repository check found the same ten broken links in the historical Traktor notes. The Mac replay uses simulated input and an offscreen window. Physical touch response, the reported 13-second freeze and eight-hour A10X acceptance remain open.

`TestBuilds/r1304` holds the fixture and build digests, settings, replay logs and Instruments traces.
