# R1202 · Use the track index when updating a grid cue

The deck checked the frame limit by scanning the whole library up to the chosen track. This check runs on the main thread when the deck commits a load without Traktor preparation. It also runs after a grid edit.

The check now uses the existing library index. It still takes the first matching track and rejects a missing ID or an anchor outside the track. If the snapshot has no index, it uses the existing fallback search.

## Compare the same saved markers

The Mac copied the metadata for 6,036 tracks to a temporary workspace. The test selected 720 Music tracks with usable grids and no Traktor preparation. It installed their markers before timing. It then checked each marker in library order and in reverse order.

| Main thread CPU time per check | Original | Indexed |
| --- | ---: | ---: |
| Median | 3,657 µs | 1.46 µs |
| 95th percentile | 4,075 µs | 1.79 µs |
| Worst | 6,379 µs | 7.67 µs |

The first 1,000 positions took a median 413 µs before the change and 1.63 µs after it. From position 5,000 the medians were 3,703 µs and 1.42 µs.

Each version ran 1,440 checks in the same order. The cue banks stayed unchanged. Both versions rejected an absent ID and an anchor at the end of the file. All 11 focused tests passed on both versions.

These Mac debug times exclude disk writes, audio opening and display updates. The [64-minute recording](r1200-cue-handoff.md) has Traktor preparation. Its load skips this check. Measure a separate track with a grid near the end of the library on the A10X after the hold.

## Evidence

The private files in `TestBuilds/r1202` use `8fded4cca` and the patches beside `linear.log` and `indexed.log`. The patches differ by one line of app code. See `times.txt` for both runs. The test used `TDJ_GRID_LOOKUP_FIXTURE` with the saved R1177 metadata. It did not open any media.
