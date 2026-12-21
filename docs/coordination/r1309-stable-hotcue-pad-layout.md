# R1309 · Keep pad layout while saved cues arrive

The [R1308 appearance probe](r1308-pending-hotcue-mount.md) recorded all eight held-pad views appearing near the first cue deadline. Mounting the empty row earlier left that transition in place and increased the pre-commit queue gap.

The trial keeps the same button and label in each slot when a saved cue arrives. The held-pad touch surface still appears for saved cues that use hold. It handles touch and accessibility in that state. The button handles taps for empty pads, delete actions and saved loops that use a tap. The holder releases or cancels only its own contact.

## Matched Release replay

Four pairs alternated binary order. Each fresh process walked 448 catalogue steps, refreshed the catalogue during loading and made one first load and three repeats. Deck A loaded the private R1235 mix. Deck B played a four-second loop. The test scheduled its cue 18 ms after every transport commit.

| Worst first-load time | Existing pads | Stable pad layout |
| --- | ---: | ---: |
| Immediate cue response | 20.05 ms | 18.93 ms |
| Immediate pre-commit queue gap | 23.50 ms | 28.24 ms |
| Immediate queue gap ending after commit | 21.67 ms | 17.99 ms |
| Held cue response | 17.49 ms | 19.16 ms |
| Held pre-commit queue gap | 27.47 ms | 29.66 ms |
| Held queue gap ending after commit | 19.61 ms | 21.10 ms |

All four first cues exceeded 16.67 ms in both versions. All 24 repeat cues met that deadline. Both immediate first cues arrived sooner with the trial. The worst held first cue and both worst pre-commit gaps grew. The app keeps the original controls.

## Verification scope

Six focused Mac tests passed in each layout, with 25 cases per layout. The hosted row registered eight touch surfaces for saved cues and zero for empty or delete pads. The checks covered cancellation during replacement, hidden pending pads, independent pad releases and stored-loop playback. The eight saved, empty, delete and pending renders matched byte for byte across both decks. These checks use the Mac touch-surface wrapper and direct model events.

All 32 private mix loads kept the exact source opening, four-second peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Four focused Release cue timing and load stage tests passed. The repository check found the same ten broken links in the historical Traktor notes.

The trial still mounted a separate touch surface for each saved pad. The next investigation can test the cost of those surfaces while preserving each slot’s contact ownership. The reported freeze and eight-hour physical A10X acceptance remain open. `TestBuilds/r1309` holds the patches, fixture and binary digests, renders and replay logs.
