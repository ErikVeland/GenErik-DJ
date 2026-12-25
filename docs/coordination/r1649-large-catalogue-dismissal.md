# R1649 · Check how catalogue size affects dismissal

The first Cue often misses its deadline before the deck reaches its first layout. [R1647](r1647-sustained-mounted-playlist.md) confirmed this across 192 mounted loads. This check varies how much catalogue data the browser retains while the same playlist and deck close.

## Matched workloads

Each comparison uses one Mac Release binary. The application source matches `c9ab866e`. Each process walks 448 catalogue steps, selects the same row in the 208-entry native playlist and uses the mounted Load slider at 346 points. Deck A loads the authorised 64-minute mix while deck B holds the four-second loop. The local Music reply waits 100 ms. The Cue limit stays at 16.67 ms with 512-frame blocks.

The control uses the saved 7,208-entry catalogue. The second fixture adds 116,110 verified metadata entries from the private transfer. It marks the new entries as not downloaded, so the Songs list keeps 7,208 rows.

The third fixture also has 123,318 catalogue entries. It exposes 96,069 of the added entries in Songs using their historical local file locations. These locations are absent from this Mac. The test uses the existing authorised files for the selected mix and peer loop.

Each expanded fixture runs before and after its own control. All replays run inside the network-denied sandbox.

## Added catalogue metadata

With the Songs list at 7,208 rows, adding 116,110 metadata entries changed the first Cue by −4.06 and +0.41 ms in the two run orders. The slowest repeats changed by −11.44 and +1.36 ms. The first full waveform took 8.23 and 6.80 ms longer, after the Music reply, and the slowest repeats changed direction. This comparison found no consistent Cue delay from the added metadata.

## Browser preparation

The first run with 103,277 Songs rows reached the replay's two-second Songs setup limit. With more setup time, Songs mounted in 2.35 seconds and the playlist picker reached its own two-second limit. Both of these runs ended before a Load gesture. The paired mounted runs gave both lists up to 12 seconds to mount and kept the original Cue deadline.

A separate Release probe measured the existing projection with the same catalogue and library. It started the timer after reading both inputs.

| Projection | 7,208 Songs rows | 103,277 Songs rows |
| --- | --- | --- |
| Songs in stored order | 98–110 ms | 574–630 ms |
| Songs in title order | 115–127 ms | 2,220–2,386 ms |
| The same 208-row Music playlist | 98–106 ms | 569–640 ms |

The playlist picker waits for the sorted Songs projection while it shows “Choose a playlist”. A selected playlist rebuilds the catalogue index to return the same 208 rows. The first change to check is reuse of the sorted Songs rows when the data and sort still match on entry to Playlists. This keeps the controller browser's ordering and removes the second sort.

A separate comparator check extracted title keys first and verified the same order across all 103,277 titles. Bridging the keys once took 537–557 ms, down from 633–636 ms in that check. Keep the current sort until a complete projection shows a reproducible gain.

## Mounted browser results

| Wait before Load | 7,208 Songs rows | 103,277 Songs rows |
| --- | --- | --- |
| Mount Songs | 153–154 ms | 2,463–2,509 ms |
| Open the 69-group playlist picker | 127–202 ms | 2,362–2,531 ms |
| Mount the selected 208-row playlist | 140–161 ms | 672–697 ms |

The table below gives the change from the control in milliseconds. Each cell reports the first load and the slowest of its three repeats.

| Stage | Control first | Larger catalogue first |
| --- | --- | --- |
| Browser close returned to first layout | −1.14 / +3.72 | −0.07 / +3.96 |
| First changed headphone buffer | −2.71 / +7.27 | −6.03 / +7.87 |
| Longest display interval | −1.96 / +9.63 | +1.64 / +6.08 |
| Full waveform mounted | +8.60 / +4.75 | −1.94 / −11.10 |
| Transport commit | +12.92 / +4.18 | −3.84 / −11.81 |

The slowest repeat Cue and display interval grew in both orders with the larger Songs list. The first Cue came sooner in both orders. The process footprint after the same catalogue walk was 200–266 MiB higher. These results show a larger repeat cost on the Mac and leave the cause of the reported A10X freeze open.

All 32 paired loads missed the 16.67 ms Cue limit. All restored 388,443 bins, 168 sections and eight cues. The peer matched 9,170,432 stereo frames with zero stream faults. All 781 checked headphone buffers after the fade matched. Two focused timing tests passed in each diagnostic build.

`TestBuilds/r1649` holds the fixture counts, input and binary digests, setup-only patches, failed setup logs and the verified timing results. Physical A10X response and the eight-hour set remain open.
