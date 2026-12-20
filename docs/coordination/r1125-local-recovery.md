# R1125 · Local library recovery on 20 December 2026

## First checkpoint

The saved build 411 audit had 1,574 registered Music entries without deep rhythm results. The [crate replay](r1123-verified-sections.md) and earlier recovery supplied 163 results for 164 entries. Two Music entries shared a recording.

Mac files were available for 1,408 of the remaining 1,410 entries. These candidates represent 1,360 distinct saved audio identities. A title or file path only selects possible sources. Acceptance requires the complete preparation hash, sample rate, channel count and frame count.

The Mac matched the first 40 identities and produced 40 automatic generation 14 revisions. The app reader then replayed all 851 pages. It accepted 203 rhythm results for 204 Music entries. That leaves 1,370 registered entries at this checkpoint. The 1,120 unregistered entries still need an audio identity. The section count remains 1,728. No results went to the iPad or the public catalogue.

The [200-recording checkpoint](r1127-packet-count.md) includes one recovery from a stale duration tag.

## Saved catalogue at 21:30 Brisbane

The reader at `834473392` checked the [saved build 411 catalogue](r1112-analysis-readback.md) against the same private files twice. The batch supplied 1,336 verified recordings. The earlier archive supplied 163. Multiple Music entries can refer to one recording.

| Lookup scope | Pages | Distinct deep rhythm results applied | Arrangements with usable cue suggestions |
| --- | ---: | ---: | ---: |
| Playlists | 851 | 1,498 | 1,728 |
| All downloads | 865 | 1,499 | 1,774 |

Both tests passed. The [wider lookup](r1136-download-scope.md) requires a separate choice. Neither test changed that preference or contacted the device or CloudKit.

| Deep rhythm status | Music entries |
| --- | ---: |
| Present at the saved audit | 4,514 |
| Missing at the audit, exact result on the Mac | 1,536 |
| Pending Mac match | 36 |
| No candidate file | 2 |
| No saved audio identity | 1,120 |
| Total | 7,208 |

The [three crates](r1123-verified-sections.md) had 138 distinct entries. Of those, 19 already had deep rhythm results, 80 now have exact matches on the Mac and 39 lack an audio identity. The table covers rhythm only. It cannot establish adoption, waveform coverage, resolved grids, keys, arrangement quality or saved cue positions on the iPad.

The private evidence is under `TestBuilds/r1125`. See `snap15-source.txt`, `snap15-summary.json`, `snap15 Music coverage.csv`, `replay-snap15-default.log` and `replay-snap15.log`. The local job continues through longer recordings. Its free space check can stop the run before the last file.

## Local evidence

The batch uses the offline MP3 recovery from R1122. The signed analysis executable from `057475342a` matched its campaign checksum. Only its local library analysis command runs. The comparison checks the revision digest, automatic status and exact audio identity before it adds each private result. Original audio, public records and the saved workspace stay unchanged.

The private folder is `TestBuilds/r1125`. The first checkpoint is in `snap01-summary.json` and `replay-snap01.log`. The low priority process records completed groups in `batch.log`. Each group retains its manifest, results, archived revisions and exceptions. Creating an empty `stop` file in that folder pauses the process after the current group. The process does not start at login.

Recheck the completed batches with the app reader. After Erik returns, compare the installed library against these results before delivery. Verify grid corrections, local waveforms and actual cue slots separately.
