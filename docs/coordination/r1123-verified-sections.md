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
