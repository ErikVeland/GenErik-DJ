# R1266 · Observe headphone badges by recording

Each mounted headphone badge reads the shared map of loaded decks. A new load can invalidate badges for recordings that are still absent from every deck. The trial observed the badge for each recording and published only a change in its headphone cue state.

The trial used the same badge in the browser and on deck artwork. A recording stayed cued while any deck had its headphone cue on. The badge state retained only the cued recording IDs.

The focused check registered 256 unrelated badge observations. Loading a deck triggered all 256 observations through the old read and zero through the new read. Cue on, cue off and two decks holding one recording gave the expected states. Five focused Mac tests passed, including the cue and stale touch checks.

## Replay conditions

The Mac used the private 64-minute recording, the saved catalogue and the four-second peer loop. Each process made one first load and seven repeats. Both versions ran first once with the browser closed and once with it expanded. The immediate source schedule requested a cue at 4 ms. The held schedule delayed the source by 100 ms and requested cues at 106, 109, 112 or 115 ms.

| Measure | Immediate control | Immediate trial | Held control | Held trial |
| --- | ---: | ---: | ---: | ---: |
| Worst first gap through saved writes | 22.49 ms | 23.74 ms | 24.32 ms | 24.30 ms |
| Worst repeat gap through saved writes | 17.15 ms | 17.58 ms | 18.74 ms | 18.73 ms |
| Repeat gaps over 16.67 ms through saved writes | 2 of 28 | 5 of 28 | 12 of 28 | 12 of 28 |
| Median repeat cue response | 11.56 ms | 11.71 ms | 3.90 ms | 11.26 ms |
| Worst simulated cue response | 14.41 ms | 14.87 ms | 14.97 ms | 16.55 ms |

All 128 loads kept the peer loop, full waveform, 168 sections and eight cues. The offline renderer recorded zero read misses, missing frames and I/O errors. All simulated cues met 16.67 ms.

The median repeat cue response grew in three of four held pairs. The median held repeat delay before the cue handler grew from 2.57 to 6.33 ms. The aggregate timing shows a delay before the handler. It cannot identify the work that occupied the main queue during each late interval.

## Keep the current badge

The trial removed the unrelated badge observations. Immediate repeats had more gaps over 16.67 ms and held repeats took longer to report cues. The app keeps the current badge. Four focused checks passed on the restored control. `TestBuilds/r1266` holds the trial patch, focused checks, binary digests and paired logs.

The Mac used simulated cues in an offscreen window. Physical touch, the reported freeze and eight-hour A10X acceptance remain open. The iPad hold continues.
