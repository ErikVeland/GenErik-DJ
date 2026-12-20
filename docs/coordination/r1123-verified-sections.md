# R1123 · Rejected arrangements

The Mac generated sections for two exact audio matches but could not export either arrangement. When a vocal section replaced the middle of an instrumental section, both remaining parts kept the original ID. The catalogue rejected the duplicate.

Both edge and vocal replacements now use the same operation. The first surviving part keeps its ID. A second part gets a new ID. Validation still rejects duplicate IDs and manual results.

## Mac checks on 20 December 2026

The regression test first produced six sections with five distinct IDs. Export failed. After the change, 32 focused tests passed. The two recordings also passed the original export checks.

| Recording | Sections | Distinct IDs before | Distinct IDs after | Landmarks |
| --- | ---: | ---: | ---: | ---: |
| Not Here All Night | 20 | 19 | 20 | 12 |
| Join Us for a Bite Remix | 14 | 12 | 14 | 13 |

The original and new arrangements matched exactly after removal of section and landmark IDs. This comparison included the timings, labels and confidence values. The private evidence is in `TestBuilds/r1123`. See `before.log`, `after.log`, `raw`, `sections-rejects` and `compare.log`.

The [verified recordings](r1122-mp3-matching.md) came from private Mac files. No results went to the public pool or the iPad. After the hold, verify the actual adoption of results, local corrections and cues on the A10X.

## Final crate replay

The reader accepted version 8 sections for all 99 registered recordings. The app could suggest at least one cue within the playable length for each one. This check used empty automatic slots. It does not establish the cue locations on the device or their musical accuracy.

| Saved crate | Entries | Deep rhythm | Version 8 sections with cue suggestions | Grid | Key | No registration |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| H&D 00 Floor Run | 59 | 47 | 47 | 47 | 39 | 12 |
| FNAF 00 Floor Run | 68 | 52 | 52 | 51 | 49 | 16 |
| FNAF Priority Requests | 25 | 10 | 10 | 10 | 10 | 15 |
| Distinct Music entries | 138 | 99 | 99 | 98 | 88 | 39 |

The crates overlap. My Ordinary Life had tempo and phase candidates but no resolved grid. The replay kept that grid unresolved. Only one active grid changed. Locked and manual grids kept their timing.

The complete saved catalogue replay covered 851 pages. It found 163 missing rhythm results and 1,728 missing arrangements with usable cues. Both results applied to 152 recordings. See `TestBuilds/r1123/Crate coverage.csv`, `reportFinal.log` and `replayFinal.log`. The [next library check](r1125-local-recovery.md) covers the remaining registered entries.
