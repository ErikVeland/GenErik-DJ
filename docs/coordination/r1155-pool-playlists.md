# R1155 · Playlist selection and shared analysis

## A missing local copy

The catalogue can contain an unavailable row before a local copy of the same source. The playlist kept the source ID. Opening the playlist selected the first row, then removed it as unavailable. The wider analysis lookup also missed the local copy. The default playlist lookup included it.

The new regression test failed in both places. It failed again after the test saved and reopened the catalogue. The saved [build 411 audit](r1112-analysis-readback.md) had 7,208 distinct source IDs. This case cannot account for its 1,120 unregistered entries. The 4,494 saved deep rhythm records all used generation 14.

## One lookup per source

The catalogue now records the first row, first local row and playlist membership for each source. The key includes the platform and persistent ID. The catalogue rebuilds the index when it reads a saved file. Linked source selection still uses the first row. A playlist uses the first local row. It keeps the original order and shows each source once.

The default pool search previously rebuilt a set of 7,097 IDs from 11,059 playlist entries on each page. It now reads the index. The [wider lookup](r1136-download-scope.md) still requires separate consent. Both settings retain the 16-name limit, exact audio checks and protection for manual preparation.

## Mac timings

The private comparison used three runs per version. It ran the original, the change twice, the original twice and the change once more. Each run used the same saved catalogue and the same local arrangement status for each recording. The table gives the median of three totals or medians. The last two columns give the largest single measurement in each group.

| Time in ms | Original | R1155 | Worst original | Worst R1155 |
| --- | ---: | ---: | ---: | ---: |
| Assemble 851 playlist pages, total | 2307.46 | 395.73 | 3.48 per page | 0.77 per page |
| Assemble 865 pages for all downloads, total | 410.64 | 400.11 | 0.68 per page | 0.67 per page |
| Select songs in all 69 playlists, total | 268.39 | 5.12 | 5.47 per list | 0.65 per list |
| Build the catalogue, median of 15 | 7.86 | 7.81 | 8.17 | 8.33 |

All six runs produced identical lists of request names, track IDs, resume positions and playlist song IDs. These times exclude network delays, payload validation, scheduled waits and display updates.

## Private replay

All 26 focused checks passed. The reader accepted 1,522 rhythm results and 1,728 arrangements with usable cue suggestions for playlists. The separate all-downloads replay accepted all 1,523 supplied rhythm results and 1,774 arrangements with usable cue suggestions. The counts match [R1153](r1153-saved-aac.md). No results went to the public pool or the iPad.

## Load response

The [same 64-minute mix replay](r1154-load-layout.md) kept the playing loop stable across 120 selections. Every opening matched. All 120 cues reached SwiftUI before commit. The renderer reported no missing frames, read misses or I/O errors and released its buffers.

| Measurement in ms | Median | Worst |
| --- | ---: | ---: |
| First layout | 15.58 | 18.64 |
| Pending mount | 12 | 14 |
| Scheduled cue to SwiftUI | 23.77 | 29.88 |
| Main queue gap to commit | 21.06 | 24.88 |
| Interval ending after commit | 10.33 | 15.46 |
| First transport commit | 65.01 | 68.34 |
| Repeat transport commit | 46.53 | 51.32 |

The largest interval started at selection on 117 loads. Check both displays, physical input, sound and adoption of shared results on the A10X after the hold.

See `TestBuilds/r1155` for the base revision, patches, `before.log`, `Membership.swift`, the compiler logs, `beforeIndex` and `index` outputs, `stats.txt`, `after.log`, `after-all.log`, `projection.log`, `tabletCueIndexed120.log` and `indexed120.txt`.
