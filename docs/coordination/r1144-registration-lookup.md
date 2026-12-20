# R1144 · Source lookup during registration

The first lookup already establishes whether a Music source has an owner. When that search failed, registration attempted to remove the source from every track. It then searched for a matching track ID. Registration now uses the existing source and track indexes. Unindexed snapshots still search in track order. Any track edit clears the indexes.

All 12 focused tests passed. They covered two sources on one track, matching IDs from different platforms, reordering, source removal, duplicate IDs, event recovery and a failed write.

## Saved library service comparison

Each run started with the same 6,036 tracks. The service registered 32 new sources with the verified mix files. Each new registration was followed by an immediate repeat. The test recorded the process CPU time and elapsed time around each call. It saved every load and verified the order of all 6,068 track IDs and 261 event IDs after reopening.

| Measurement in ms | Before | Indexed | Indexed repeat |
| --- | ---: | ---: | ---: |
| Median CPU for new source | 89.72 | 48.07 | 49.45 |
| Median elapsed for new source | 119.40 | 65.30 | 68.06 |
| Worst elapsed for new source | 694.64 | 995.01 | 252.72 |
| Median CPU for repeat | 13.11 | 0.07 | 0.07 |
| Median elapsed for repeat | 15.51 | 0.28 | 0.08 |
| Worst elapsed for repeat | 658.92 | 361.63 | 9.93 |

The index saves CPU time. Elapsed time still varies. In the first indexed run every repeat used less than 1 ms of CPU, yet one call took 362 ms.

The separate offscreen replay used the [saved workspace and verified peer opening](r1142-library-replay.md). Its two new registrations entered the actor within the same millisecond as the request. The transport committed at 193.94 and 173.51 ms. The pending view mounted within 9 ms across 12 selections. The largest callback gap was 47.10 ms. The audio checks passed and stream memory returned to zero.

The private evidence is in `TestBuilds/r1144`. See `lookup.log`, `Registration.swift`, `before.log`, `summary.txt`, `second-index.log`, `repeat.txt`, `replay-indexed.log` and `replay.txt`. The replay reused the first indexed benchmark log name. The first summary and executable remain. The repeat used that executable and a separate log.
