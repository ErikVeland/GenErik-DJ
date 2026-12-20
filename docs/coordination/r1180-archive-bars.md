# R1180 · Distinguish pool matches from full preparation

The shared rhythm record contains deep beat analysis. The private Mac archive also contains the first pass at the bar grid. Deep analysis can accept a new grid or retain the earlier one. A retained grid can still need bar analysis.

The Mac replay now counts outstanding preparation, bar analysis, missing grids, missing keys and changed grids after a match. It checks full frame coverage for every matched track.

## Replay the saved build 411 library

The wider lookup used the [1,523 private rhythm results](r1153-saved-aac.md) for 1,572 Music entries. The playlist lookup applied 1,522 results. The wider lookup applied all 1,523. These counts overlap. The test left the download preference unchanged.

The wider replay left 1,009 requests for bar analysis. Seventy tracks lacked a grid and 79 lacked an accepted key. These groups overlap. Only 377 of 1,523 had a grid, a key and no further preparation request. That check excludes waveforms, sections and cues.

One automatic grid changed. Music Box (Remix) kept its tempo and anchor. The opening bar correction changed the downbeat offset from zero to two. The test left the saved library untouched.

## Check the separate Mac archives

The private comparison verified the digest of each archive. It checked the audio hash, frame count, sample rate and channels. The test compared every beat at the nearest audio frame for matching ranges. It also checked the bar offset and the effect on the local grid.

| Reason for withholding or reviewing the bar result | Tracks |
| --- | ---: |
| Different timing | 902 |
| Missing information for the comparison | 62 |
| Same beats without a detected downbeat | 32 |
| Same beats and a matching downbeat | 13 |

The last two groups covered 360,210 beat positions. The comparison kept the saved preparation, key and timing. No archive fields entered the public records. A blanket import could change the timing.

## Reopen the historical recordings

The [long recording run](r1175-large-arrangements.md) completed three more full arrangements. Each result passed the command line validator and kept its original sections and landmarks.

| Recording | Original bytes | Shared bytes | Sections | Landmarks |
| --- | ---: | ---: | ---: | ---: |
| The Wedding DJ | 77,930 | 18,269 | 177 | 162 |
| GenErik Dances In September | 67,226 | 15,593 | 168 | 123 |
| GenErik Relives His Boyhood | 94,670 | 21,758 | 203 | 203 |

The stored replay reopened all 48 rhythm matches and 6,460,856 waveform bins. It restored 12 older and 33 current arrangements with cue suggestions. Three long recordings remain. Forty-five tracks still requested bar analysis. Four lacked accepted keys.

One recording overlaps the build 411 library. Two Music entries for GenErik Relives His Boyhood had the same 203,662,176 frames and full audio digest. One kept a library ID that differed from the digest. A single rhythm record and arrangement served both entries. The two-entry test omitted waveform files. Check the separate cache recovery path next.

## Evidence

The Mac used `045a0966f` and `TestBuilds/r1180/report.patch`. See `full.log`, `playlists.log`, `measure.log`, `extra.log`, `Bar checks.csv` and the `Pair` logs. The first crate replay lacked `stored.json`. The separate copy marked all arrangements for lookup and recovered all 138. See `crates.log` and `crateReplay.log`.

The long recording evidence is in `TestBuilds/r1175`. See `two-check.log`, `three-check.log`, `snapF` and `snapG`. These tests used saved files. Check actual adoption and playback on the iPad after the hold.
