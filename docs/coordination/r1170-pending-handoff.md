# R1170 · Waveform preview during playback preparation

The [timed cue replay](r1168-cue-phases.md) exposed a second wait around the transport request. The model queued a playback task and immediately cleared the pending selection and waveform. SwiftUI could then build the full deck before the playback task ran.

The Mac held the playback queue after a real source opening. The original code cleared the preview while the task waited. The new test checks the preview against the decoded waveform. It presses Play during the wait and checks the playing state after release.

## Compare three changes

Each run loaded two copies of the same 64-minute mix. The other deck played a four-second loop. Each pass scheduled a headphone cue 4, 12, 20 or 28 ms after selection. The test used the tablet panel layout, 6,036 saved tracks and 7,210 Music entries. The private Mac arrangement job continued during all runs.

The control ran before and after the trials. Each block had 32 loads. The two routes reversed order on the second block. The first trial stopped after one block per route because both runs failed.

The gap includes intervals across transport commit and through the final writes. The cue time starts when the input falls due and ends when SwiftUI reports the new state. Each pair gives the median and worst time in ms.

| Handoff | Loads | Highlighted gap | Saved ID gap | Highlighted cue | Saved ID cue |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original | 128 | 14.07 / 20.66 | 13.93 / 24.44 | 9.01 / 24.41 | 9.00 / 20.05 |
| Both at acceptance | 64 | 18.15 / 22.50 | 18.33 / 23.55 | 7.00 / 16.90 | 8.20 / 17.60 |
| Both at request | 128 | 12.99 / 21.79 | 12.33 / 21.73 | 10.68 / 20.03 | 11.56 / 17.91 |
| Header first, waveform at request | 128 | 12.96 / 18.15 | 12.28 / 18.68 | 8.42 / 17.01 | 10.94 / 15.96 |

Waiting for acceptance delayed the deck update. Five cues fell due after commit. Five more fell due during the load but their handlers ran after commit. The test retained both failures.

Moving both updates to the request reduced the wait before the playback task. The 20 ms cues suffered. For saved IDs their median response rose from 5.18 to 14.35 ms.

The split update reduced the 95th percentile and worst response on both routes. The saved ID median increased by 1.94 ms. All 128 handlers ran before commit. SwiftUI observed 12 changes after commit, up from two in the control. Timing relative to commit alone cannot measure response time.

The split update restores the header when registration finishes. The pending waveform stays visible until the playback task starts. Only the current load can release that preview. Deck recall and loads without a direct opening keep their earlier behaviour.

## Longer replay

The new test failed on the original code. All 20 focused checks passed after the change. The Mac repeated 120 loads per route. Each route had two first registrations and 118 repeats.

| Worst time in ms | Highlighted row | Saved ID |
| --- | ---: | ---: |
| Selection to pending view mount | 12 | 7 |
| Selection to source opening return | 19 | 13 |
| Cue to handler | 15.62 | 13.38 |
| Cue to SwiftUI | 22.13 | 17.64 |
| Main queue gap through writes | 19.80 | 19.23 |
| Selection to transport commit | 53.59 | 52.18 |

All handlers ran before commit. SwiftUI reported seven highlighted cues and 13 saved ID cues after commit. All openings matched. The other deck kept its generation and loop. The offline renderer reported zero missing frames, read misses or I/O errors. Both runs released their stream buffers.

These times exclude display presentation and physical input. Keep the remaining delays open. Verify both screens, queued Play, touch response and audible continuity on the A10X after the hold. This test cannot establish the cause of the 13-second stall or prove an eight-hour set.

The private evidence in `TestBuilds/r1170` uses `e6280bc94`. Each log has a source revision and patch. See `Detail.txt`, `Saved.txt`, `Extended.txt`, the failed `holdBefore` and `splitBefore` tests, both failed `Held1` trials and `focused.log`.
