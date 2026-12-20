# R1184 · Verify section timing across the two saved libraries

The Mac finished all 21 vocal windows for GenErik End of Year Mix 2014. The recording runs for 207 minutes. The original reply contained 462 sections and 273 landmarks. The [compact export](r1175-large-arrangements.md) reduced 166,962 bytes to 37,095. The reader recovered every section and landmark. The command line validator returned the same name and bytes.

Alignment to the saved grid left 453 sections and eight cue suggestions. The track still needs bar analysis.

## Compare two reply orders

The [updated pool reader](r1183-sections-first.md) reopened both libraries from disk. The test compared every stored arrangement and cue set with the direct result on the final local grid. All available results matched. The audit flags were identical for both reply orders.

| Saved Mac replay | Crate recordings | Historical recordings |
| --- | ---: | ---: |
| Full rhythm and waveform | 138 | 48 |
| Version 8 arrangements | 138 | 34 |
| Version 6 arrangements | 0 | 12 |
| Sections after alignment | 1,792 | 1,521 |
| Suggested cues | 1,050 | 329 |
| Tracks with no audit flags | 119 | 0 |

The historical library still has 45 requests for bar analysis and four unresolved keys. The older arrangements have a version flag. These groups overlap. Retro Party and Hello Sailors still lack an arrangement at this checkpoint.

The historical replay used all 6,460,856 waveform bins. Each lookup mode used ten pages when both kinds of reply were available. The separate storage test used 15 pages when sections arrived first.

## Check the remaining delays

Of [80 Mac loads](r1183-sections-first.md), six had a main queue interval above 16.67 ms. Four crossed playback commit. Two started at selection. In those two, layout took 13.31 and 13.47 ms of main thread CPU time. The queue interval also included dispatch and the first offline audio block.

Two different loads had scheduled cue responses above 16.67 ms. One used the highlighted row and one used the saved ID. Neither had a queue interval above 16.67 ms. Keep both measurements for device testing.

## Evidence and limits

The Mac ran the storage and timing checks on `cdff07685` or its identical source patch on `11b848b67`. See `TestBuilds/r1183` for `intervals.txt`, `historical.log`, the two history text files and `finalSplitCrates.log`. Another 19 focused tests passed on the merged source. See `combined.log`.

The private analysis tools used the [R1175 source](r1175-large-arrangements.md). See `TestBuilds/r1175` for `snapH-check.sha`, `snapH-check.log`, `snapH.log` and `snapH`. The original binaries matched their recorded digests. The Swift build has since replaced the intermediate static library.

These results cover private files and earlier or simulated Music registrations. They do not confirm publication, installed cues, physical response or audible continuity. The iPad remains on hold.
