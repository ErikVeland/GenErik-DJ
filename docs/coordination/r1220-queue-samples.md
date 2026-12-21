# R1220 · Measure main thread work across the longest queue gap

The Mac replay now reports the thread for each load stage. It keeps the sample indices for the longest interval from selection through the final writes. A transport commit can fall inside that interval. The replay checks the full duration against the previous two measurements.

The samples bracket the selection and writes. They can include a small amount of work outside the timer interval. The largest difference in this run was 0.07 ms. The app and audio callback have no new probes.

## Repeat the 64-minute mix

The [hotcue row](r1219-deck-handoff.md) stayed open. Deck B played a four-second loop. The first 96 loads used a cue at 4 ms. The next 96 varied the delay between 4, 12, 20 and 28 ms.

| Load stage | Thread in all 192 loads | Median from selection | Worst |
| --- | --- | ---: | ---: |
| Read complete | Worker | 4 ms | 6 ms |
| Opening preview ready | Worker | 7 ms | 10 ms |
| Pending view mounted | Main | 7 ms | 10 ms |
| Opening returned | Main | 15 ms | 39 ms |
| Deck request | Main | 19 ms | 55 ms |
| Transport request | Main | 29 ms | 81 ms |
| Transport commit | Main | 44.21 ms | 97.17 ms |

The table uses whole milliseconds from the stage log except for commit. The offline renderer reported zero missing frames, source read misses and I/O errors.

There were 51 queue gaps over 16.67 ms. Of these, 48 began at selection. The main thread used at least 90% of the sampled interval in 45 of those 48 cases. The first layout used a median of 13.34 ms of CPU time. From the first offline render to the callback, the median was 3.19 ms.

## Follow the slowest cue

On load 34 of `runMatchedCycle0early17.log`, the worker finished the read at 4 ms and the preview at 8 ms. The main queue gap was 39.58 ms. The main thread used 27.35 ms of CPU over the 39.60 ms sample. The layout used 15.83 ms of CPU. The interval between the offline render and first callback used 11.01 ms of CPU.

The cue waited 34.24 ms for its handler. SwiftUI reported the change 43.52 ms after the cue fell due. This was the only late cue in the 192 loads. The test does not identify the cause of the 12.25 ms outside main thread CPU time.

The previous 50.85 ms queue gap did not recur. Its trace lacks the CPU samples for these endpoints. The 13-second iPad freeze remains unresolved. Isolate the first layout and subsequent callback work. Check actual frame gaps, touch and audible output on the A10X after the hold.

## Evidence

Five focused tests passed. They include selection, a gap across commit, a gap after the last callback and an empty timer history. The private logs in `TestBuilds/r1220` use 453505a30 and `final.patch`. See `results.txt`, `Matched-Stagger-gaps.csv` and the four replay logs.
