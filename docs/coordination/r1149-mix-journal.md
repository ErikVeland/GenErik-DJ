# R1149 · Save the first-minute grid with the playback journal

The [previous check](r1148-mix-hints.md) found another full save when the app applied an automatic mix hint. The library now writes the changed track and any pending registrations to the same [atomic journal](r1143-load-journal.md). It adds no history event for the hint. A new workspace still gets a full save. Manual preparation saves still consolidate the journal.

The service rechecks the source and recording after the request reaches the library queue. It skips changed audio, manual and locked grids, user edits and tracks that already have a grid. It starts with the current preparation so that unrelated edits survive. The existing key policy protects a corrected key. Consolidate the journal with the current reader before a downgrade.

## Mac results

The original test failed on `d5156826` because the library file changed. All 13 focused checks passed with the new writer. They include a failed write, retry, two staged registrations, a subsequent load event, waveform recovery and full consolidation. They also cover a different source, a changed fingerprint, a locked empty grid, a manual grid and a corrected key.

The six-load replays used the same synthetic hints, [tablet panel policy](r1146-panel-replay.md), saved catalogue, 64-minute mix and playing peer. The test requested a headphone cue during each load. All times are milliseconds.

| Measurement | Original | Journal | Journal repeat |
| --- | ---: | ---: | ---: |
| First two transport commits | 70.05, 62.44 | 67.36, 66.66 | 69.33, 70.16 |
| First two waits for outstanding writes | 851.72, 901.99 | 1.70, 1.88 | 1.62, 3.25 |
| Worst main queue gap to commit | 25.99 | 26.51 | 23.85 |

The wait starts after 36 offline audio blocks. It includes all outstanding writes. It does not measure the duration of a single save.

## 120 selections with cue input

All 120 actions reached SwiftUI before transport commit. The longest scheduled input to handler time was 17.12 ms. The longest input to SwiftUI change was 27.20 ms. The longest main queue intervals were 27.02 ms up to commit and 23.58 ms across or after commit. The longest wait for outstanding writes was 5.14 ms.

The pending view mounted at a recorded maximum of 11 ms. Transport committed at 70.84 and 69.32 ms for new sources and within 52.59 ms on repeats. The loop and all openings matched. The offline reader reported no read misses, missing frames or I/O errors. The stream allocation returned to zero.

This test does not explain the [1.73 s profiled gap](r1147-cue-response.md#separate-sampler-run). The actual A10X, both displays, physical inputs, external sound and full set still need verification after the hold.

See `TestBuilds/r1149` for the source revision, patches, `rewrite.log`, `journal.log`, `hints.txt`, `combined.txt`, `extended.txt` and the three `tabletCue` logs.
