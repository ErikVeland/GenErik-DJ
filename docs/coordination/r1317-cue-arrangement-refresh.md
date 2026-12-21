# R1317 · Compare arrangement refresh on a headphone cue

The [R1316 replay](r1316-arrangement-readout-restore.md) found that the headphone cue handler published the first arrangement header on the loading deck. Publishing it earlier with the saved sections lengthened the wait for the cue handler.

This trial lets the regular playback monitor publish arrangement readouts when a headphone cue refreshes the mixer. The cue action still submits the same transport command and publishes its mixer state and the playback snapshot. Without a playback monitor, it uses the complete refresh. The test checks both cases without waiting for a display frame.

The paired Mac replay takes both timings from one Release binary. It checks when the saved sections and header first notify their observers, when the cue reaches the native queue, and when SwiftUI reports the cue change.

The offscreen window uses the replay's own 33 ms refresh loop. The first run stopped when it checked for the app's playback monitor. The matched runs use the existing replay loop in both modes. The focused test exercises the actual monitor guard in the model.

## Matched Release replay

Each fresh Mac process walked 448 catalogue steps, refreshed the catalogue during loading and made one first load and three repeats. Deck A loaded the private 64-minute R1235 mix. Deck B played the four-second peer loop and received its cue 18 ms after transport commit. Run order reversed for immediate replies and for replies held for 100 ms.

| First-load measure | Complete cue refresh | Arrangement on regular refresh |
| --- | ---: | ---: |
| Header notification after cue handler entry | 0.24 to 0.26 ms | 0.34 to 0.35 ms |
| Native submission to SwiftUI cue observation | 7.46 to 8.23 ms | 7.24 to 7.60 ms |
| Worst immediate cue response | 22.83 ms | 18.82 ms |
| Worst held cue response | 18.50 ms | 19.84 ms |
| Worst immediate queue gap ending after commit | 23.09 ms | 19.73 ms |
| Worst held queue gap ending after commit | 21.00 ms | 21.58 ms |

In all four deferred first loads, the regular refresh published the header 6.89 to 7.27 ms before SwiftUI reported the cue. The header still entered the same interval between the handler and the cue observation. The two immediate handlers ran earlier in the deferred mode. That part of the measured difference preceded the refresh choice. Both held first cues took longer with the deferral. Keep the complete cue refresh.

All eight first native submissions reached the command queue within 16.67 ms. Three first SwiftUI cue observations exceeded that limit in the complete mode and four in the deferred mode. All 24 repeat cues met it.

## Verification scope

Seven focused Release tests passed on the trial. They checked immediate cue state and snapshot observation with and without the model's playback monitor. Four timing and load stage checks passed on the restored build. All 32 timed loads retained the exact source opening, four-second peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The repository check found the same ten broken links in the historical Traktor notes.

The Mac used an offscreen window and simulated cue input. The reported 13-second freeze and eight-hour physical A10X acceptance remain open. `TestBuilds/r1317` holds the trial patches, initial failed run, fixture receipts, Release results and replay logs.
