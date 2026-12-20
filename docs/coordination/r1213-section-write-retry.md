# R1213 · Recover sections after a deck file write fails

A pool page can save rhythm before it saves the arrangement. Once the app had rhythm, it kept no copy of the section reply if the deck write failed. An offline restart then lost the sections and cue suggestions.

## Reproduce the loss

The Mac test blocked only the destination for the deck file in a temporary library. It supplied valid rhythm and sections. The app saved rhythm, reported the file error and kept the page position. After restart, the test supplied an empty reply or a network error. All four cases failed on the original code with versions 6 and 8.

The reader now tries to keep that verified reply on the file queue when the deck write fails. It checks playback, the protected track, the library version and consent again. It skips this extra write if the disk is full. The original error still reaches the caller. Successful writes have no extra step.

The [existing recovery path](r1209-pending-sections.md) checks the recording again and aligns the sections to the saved grid. The app clears the temporary reply after the deck file saves. Recovery still requires space and permission to save the temporary copy. A cancelled task can still require a fresh lookup.

## Verify the results

All four cases passed. The Mac ran 15 focused tests and six storage replays. The replays checked both reply orders and 99 temporary record failures. The results matched [the previous checks](r1210-arrangement-paths.md).

A separate Mac test blocked each deck file in three temporary libraries after rhythm had saved. It checked the original error and cursor for each write. It then reopened the models and simulated a network error on each page. The test set the starting position of each page. It did not measure the normal retry delay.

| Saved set | Blocked writes | Offline pages | Restored | Usable deck cues |
| --- | ---: | ---: | ---: | ---: |
| Crates | 138 | 18 | 138 | 926 |
| Other saved recordings | 152 | 19 | 152 | 1,021 |
| Historical registrations | 48 | 6 | 48 | 334 |

Every arrangement, cue suggestion and source version matched the original. All temporary replies cleared. The crate set still includes 39 simulated registrations and 19 recordings with flags. The Mac replay cannot establish live pool coverage, device adoption or how often this error occurs.

Private evidence in `TestBuilds/r1213` uses 0b4abd08a with the patch beside each log. See `before.log`, `final.log`, `compare.txt`, `probe-only.patch`, the three probe logs and `compare-probe.txt`. The app and regular tests exclude the large fault test. Check the iPad only after the hold.
