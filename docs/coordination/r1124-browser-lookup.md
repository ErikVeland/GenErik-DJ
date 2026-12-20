# R1124 · Prep list and selection lookup

The iPad browser joined the full library to the visible rows twice when it drew the prep list. Each pass copied every row and checked each ID. Restoring a playlist position, looking up a selection and locating the controller row could also search every visible row.

The library worker now retains the Music index and adds the local file rows. The unfiltered Songs list shares that index. A playlist, sort or filter can change row positions, so the worker indexes those rows separately. It checks for cancellation every 256 rows. The browser looks up each queued ID in display order. A visible occurrence takes priority. The full index can find a song hidden by a search. The browser still shows missing IDs in queue order.

## Mac checks on 20 December 2026

All 25 focused checks passed twice. The second run added checks for sorting, filtering and clearing a search. The harness used 25 queued songs and one missing ID. It checked the returned order, unavailable IDs and selection of the last song. The old executable used the projection from `738ab7f07`. The new executable used R1124. Four separate processes ran in the order new, old, old, new. Each performed nine prep list lookups and 21 selection lookups at each library size.

| Measurement | Previous | R1124 |
| --- | ---: | ---: |
| Median prep lookup at 7,208 songs, ms | 2.946 to 3.050 | 0.0088 to 0.0090 |
| Median prep lookup at 115,000 songs, ms | 58.62 to 59.69 | 0.0057 to 0.0059 |
| Worst prep lookup at 115,000 songs, ms | 64.961 | 0.0295 |
| Peak resident memory, decimal MB | 259.44 to 260.47 | 182.27 to 182.63 |

The comparison measures the lookup and process memory with the full Songs list. It excludes SwiftUI layout and presentation. A separate row index for a sorted list uses additional memory. The queue path only runs with the prep list open. These results cannot explain the first pending frame in a load with the list closed.

See `TestBuilds/r1124` for the private harness, `isolated-*.log`, `bench1.log` and the focused browser tests. After the hold, check selection and touch response with both detail tabs and the same playing peer on the A10X.
