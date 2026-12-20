# R1161 · Load history during a pool write

## The final write

The [earlier test](r1160-pool-save.md) cancelled a save during encoding. This test used a temporary callback immediately before the atomic write. The baseline used `aafca8695`. Each trial saved three verified pool results in a private copy of the 6,036-track library.

In the first four trials the file write took 6.48 to 17.18 ms. The test asked for a mix during the write. Every reopened library retained all three results, the new recording and its load event.

The next comparison alternated two requests. One requested the mix 100 ms after the write started. The other requested it during the write. Each version ran four trials per condition. The audio opening was ready before the request. Each test used a fresh library copy.

## Reuse track positions

The original version rebuilt the index after storing one waveform in the cache. A shorter metadata record replaced the track at the same position. Its ID and Music sources stayed the same. The same work could follow a change to a mix hint or a pool match.

The library now reuses both position maps when a replacement keeps the same ID and linked Music sources. Each replacement gives the browser a new index handle so it can refresh the row. A change to the ID or sources clears the index. Adding, removing or moving a track still clears it.

| During the write, median / worst in ms | Original | Revised |
| --- | ---: | ---: |
| Register mix | 51.97 / 53.16 | 46.24 / 62.38 |
| Save history | 40.90 / 45.10 | 11.60 / 13.14 |
| Both operations | 93.49 / 97.01 | 57.78 / 75.52 |

| After the write, median / worst in ms | Original | Revised |
| --- | ---: | ---: |
| Register mix | 38.02 / 39.63 | 38.91 / 40.79 |
| Save history | 41.23 / 42.75 | 7.85 / 9.82 |
| Both operations | 78.31 / 82.38 | 46.76 / 50.60 |

The history step took less time in both conditions. The worst registration took longer in both. Each new registration still adds a recording. The atomic write still holds the library queue. The slowest write took 23.14 ms. All 20 reopened libraries matched their live snapshots.

## Regular Mac checks

All 44 focused checks passed. They included the new metadata, identity and source change cases. They also checked independent snapshots, browser updates, index release and journal recovery.

The two private pool replays kept their [previous counts](r1160-pool-save.md). Playlist lookup accepted 1,522 rhythm results and 1,728 arrangements with cue suggestions. Lookup across all downloads accepted 1,523 rhythm results and 1,774 arrangements with suggestions.

The [highlighted Music replay](r1159-selection-layout.md) used the 64-minute mix and a four-second loop on the other deck. This separate test had no pool write. All 120 openings matched. All scheduled cues reached SwiftUI before commit. The renderer reported no missing frames, read misses or I/O errors. It released all stream buffers.

| Mac measurement in ms | Median | Worst |
| --- | ---: | ---: |
| First layout | 17.02 | 22.46 |
| Pending view mount | 13 | 18 |
| Scheduled cue to handler | 18.42 | 23.87 |
| Scheduled cue to SwiftUI | 26.01 | 32.00 |

| Mac measurement in ms | Median | Worst |
| --- | ---: | ---: |
| Main queue interval through commit | 22.68 | 28.12 |
| Interval ending after commit | 10.02 | 16.90 |
| First transport commit | 71.10 | 73.19 |
| Repeat transport commit | 48.83 | 54.91 |

The largest interval started at selection in 119 of 120 loads. The first layout still needs work. After the hold, check actual display gaps, touch response, sound, pool adoption and the eight-hour set on the A10X.

See `TestBuilds/r1161` for each revision and patch. The private logs include `before.log`, `repeat.log`, `after.log`, `latencies.txt`, `focused.log`, `pool0.log`, `pool1.log`, `tabletCueDetailIndexed120.log` and `indexed120.txt`.
