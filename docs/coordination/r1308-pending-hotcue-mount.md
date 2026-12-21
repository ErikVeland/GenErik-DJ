# R1308 · Mount the disabled hotcue row during pending selection

The [R1307 Mac replay](r1307-hotcue-row-cost.md) isolated the first hotcue row as a contributor to late cue response. The row normally mounts when the deck first has a track. A pending selection on an empty deck reserves the same space with a clear view.

The trial mounts the existing row in that space as soon as the pending selection reserves it. The existing visibility modifier hides the row, blocks input and accessibility actions, and cancels held contacts until the deck is ready. The test uses the same pad views, cue restore, and detail and overview layouts.

## Matched Release replay

Four pairs alternated binary order and used the private R1235 64-minute mix and a four-second peer loop. Each process walked 448 catalogue steps and refreshed the catalogue during the load. Each made one first load and three repeats. The cue was due 18 ms after every transport commit.

| Worst first-load time | Existing mount | Earlier row mount |
| --- | ---: | ---: |
| Immediate cue response | 19.58 ms | 19.72 ms |
| Immediate pre-commit queue gap | 24.07 ms | 32.02 ms |
| Immediate queue gap ending after commit | 18.58 ms | 18.33 ms |
| Held cue response | 19.36 ms | 19.48 ms |
| Held pre-commit queue gap | 27.01 ms | 32.64 ms |
| Held queue gap ending after commit | 20.96 ms | 21.74 ms |

Both versions had four late first cues. All 24 repeat cues met 16.67 ms. Every paired first pre-commit gap grew with the earlier row. All four of those trial gaps began at selection. The largest took 32.64 ms and used 32.69 ms of main-thread CPU between the recorded sample endpoints. The provider request still reached its worker within 0.35 ms of selection. Keep the existing mounting path.

All 32 timed loads kept the exact source opening, full waveform, 168 sections and eight cues. The offline renderer kept the peer loop with zero read misses, missing frames or I/O errors.

## When the controls appear

Four separate replays recorded SwiftUI appearance callbacks. The first row appeared with zero cues in each run. All eight held-pad views appeared when the saved bank arrived. Times are relative to the first transport commit.

| First appearance | Existing mount | Earlier row mount |
| --- | ---: | ---: |
| Immediate empty row | −21.02 ms | −37.48 ms |
| Immediate held-pad views | +19.03 ms | +18.47 ms |
| Held empty row | −12.60 ms | −105.82 ms |
| Held held-pad views | +17.31 ms | +18.48 ms |

The trial moved the empty row earlier. The eight held controls still appeared together near the first cue deadline. No row or held-pad view mounted again during the 12 repeat loads in this probe. The next check can target the transition from empty buttons to held controls while preserving touch ownership.

## Verification scope

Both modes passed four focused Mac tests with ten parameter cases each. They covered empty deck layout, pending waveform height and ownership, and cancellation and visibility of held pads. All four pending renders matched byte for byte. The 16 appearance replays kept the same private fixture, peer loop, waveform, sections and cues. The offline renderer reported zero read misses, missing frames and I/O errors. Four focused Release cue timing and load stage tests passed. The repository check found the same ten broken links in the historical Traktor notes.

The Mac used simulated input and an offscreen window. The reported freeze and eight-hour physical A10X acceptance remain open. `TestBuilds/r1308` holds the trial and diagnostic patches, digests, images and replay logs.
