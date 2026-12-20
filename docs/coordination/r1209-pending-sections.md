# R1209 · Restore saved sections before rhythm arrives

A deck load can stop a cache write after the app saves the original pool reply. The app needs that reply to rebuild the cache offline. [Earlier recovery](r1193-local-recovery.md) skipped recordings without deep rhythm.

The Mac test recreated that state in a temporary workspace. It kept the original reply and removed the deck copy and page position. The old app missed all four cases. Versions 6 and 8 both failed with an empty reply and with a network error.

## Use the local reply

The reader checks the saved audio identity and section data on the file queue. It can restore sections against the current grid before rhythm arrives. It keeps the original for the next alignment. A valid newer version takes priority over an older one.

A failed lookup leaves the page position unchanged. The next request waits at least five minutes. Sharing must remain enabled and playback must remain idle. The reader still checks only the current page. It cannot recreate a reply that never arrived.

All four cases passed. The test rejected a different audio digest. Starting a load or disabling sharing during lookup prevented the write. The first alignment produced one section. The later grid restored both sections and the verse cue at frame 44,100.

## Replay the saved recordings

Fifteen focused Mac tests passed. Six storage replays matched [the previous results](r1207-repeatable-grid.md) in both orders, including recovery from 99 simulated record failures.

A separate Mac test removed each temporary deck copy in turn before delivering rhythm. It simulated a failed connection at that recording. The app restored the following arrangements and cue suggestions from the saved originals.

| Saved set | Restored before rhythm | Original replies retained |
| --- | ---: | ---: |
| Crates | 80 of 80 | 80 |
| Other saved recordings | 152 of 152 | 152 |
| Historical registrations | 48 of 48 | 48 |

The other 58 crate recordings already had rhythm. After rhythm arrived, all three sets matched the previous timing, section counts, deck cue counts and audit flags. The crate replay still had 19 flagged recordings and 926 usable cues. It used 39 simulated registrations.

Private evidence in `TestBuilds/r1209` uses `2c42b6ce8` and the patch beside each log. See `before.log`, `final.log`, `compare.txt`, `probe-only.patch`, the three probe logs and `probe-compare.txt`. The app and regular tests exclude the interruption probe. Verify the actual pool replies and deck slots on the A10X after the gig hold.
