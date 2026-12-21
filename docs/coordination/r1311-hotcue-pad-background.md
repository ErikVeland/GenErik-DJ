# R1311 · Draw hotcue backgrounds behind their labels

The [R1310 surface check](r1310-held-pad-surface-cost.md) found that the first cue could still arrive late with all eight held-pad touch surfaces absent. Host layout and layer commits still occupied the cue wait. The pad face uses a stack with a rounded shape and a label. The trial makes the label fill its allocated frame and draws the same rounded shape as its background. The row keeps the same buttons, hold surfaces, cue restore and waveform markers.

## Matched Release replay

Each fresh process loaded the private R1235 64-minute mix against a four-second loop on the peer deck. The test walked 448 catalogue steps, refreshed the catalogue during each load and made one first load and three repeats. Both versions ran first with an immediate source and a source held for 100 ms. The peer cue was due 18 ms after every transport commit.

| Worst first-load time | Existing pad face | Shape behind the label |
| --- | ---: | ---: |
| Immediate cue response | 19.82 ms | 21.10 ms |
| Immediate pre-commit queue gap | 27.30 ms | 23.11 ms |
| Immediate queue gap ending after commit | 18.47 ms | 21.36 ms |
| Held cue response | 19.35 ms | 18.20 ms |
| Held pre-commit queue gap | 25.18 ms | 27.72 ms |
| Held queue gap ending after commit | 22.05 ms | 20.50 ms |

Both immediate first cues grew with the trial. Both held first cues arrived sooner. All four first cues exceeded 16.67 ms in each version and all 24 repeat cues met it. The immediate queue gap ending after commit grew. First provider requests reached a worker within 0.33 ms of selection in both versions. Keep the existing pad layout.

## Verification scope

Both layouts passed six focused Mac tests with 27 cases each. The checks covered empty and pending deck geometry, held-pad cancellation and independent cue release, and stored-loop playback. All 16 hosted renders matched byte for byte. They cover saved, empty, delete and pending pads on both decks at 900 × 56 and 366 × 40 points.

All 32 private mix loads kept the exact source opening, four-second peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Four Release replay timing and load stage tests passed. The repository check found the same ten broken links in the historical Traktor notes.

The reported freeze and eight-hour physical A10X acceptance remain open. The Mac used simulated input and an offscreen window. `TestBuilds/r1311` holds the patches, binary and fixture digests, pad renders and replay logs.
