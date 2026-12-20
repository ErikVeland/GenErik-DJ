# R1125 · Local library recovery on 20 December 2026

## First checkpoint

The saved build 411 audit had 1,574 registered Music entries without deep rhythm results. The [crate replay](r1123-verified-sections.md) and earlier recovery supplied 163 results for 164 entries. Two Music entries shared a recording.

Mac files were available for 1,408 of the remaining 1,410 entries. These candidates represent 1,360 distinct saved audio identities. A title or file path only selects possible sources. Acceptance requires the complete preparation hash, sample rate, channel count and frame count.

The Mac matched the first 40 identities and produced 40 automatic generation 14 revisions. The app reader then replayed all 851 pages. It accepted 203 rhythm results for 204 Music entries. That leaves 1,370 registered entries at this checkpoint. The 1,120 unregistered entries still need an audio identity. The section count remains 1,728. No results went to the iPad or the public catalogue.

The [200-recording checkpoint](r1127-packet-count.md) includes one recovery from a stale duration tag.

## Local evidence

The batch uses the offline MP3 recovery from R1122. The signed analysis executable from `057475342a` matched its campaign checksum. Only its local library analysis command runs. The comparison checks the revision digest, automatic status and exact audio identity before it adds each private result. Original audio, public records and the saved workspace stay unchanged.

The private folder is `TestBuilds/r1125`. The first checkpoint is in `snap01-summary.json` and `replay-snap01.log`. The low priority process records completed groups in `batch.log`. Each group retains its manifest, results, archived revisions and exceptions. Creating an empty `stop` file in that folder pauses the process after the current group. The process does not start at login.

Recheck the completed batches with the app reader. After Erik returns, compare the installed library against these results before delivery. Verify grid corrections, local waveforms and actual cue slots separately.
