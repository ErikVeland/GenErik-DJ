# R1190 · Check cue response during three playback updates

The earlier Mac replay scheduled a headphone cue on deck B up to 28 ms after selection. The [slow section update](r1188-first-layout.md) often occurred later. The replay can now schedule the input 1 ms into the first, second or third playback update. It records the delay to the handler and the extra wait for SwiftUI to read the change.

## Compare the same audio and selection

The Mac used the same saved recording, tablet layout, library, four-second loop and offline renderer as R1188. Each version ran 96 loads. The test used the highlighted Music row and saved ID. It used 9, 17 and 33 ms for the first playback delay. Each run used a first load and a repeat. No run forced layout after the playback update.

The control reversed only the two cue view files from R1188. The first comparison ran the revised views first. The second ran the old views first. It recorded whether the model had a section label before and after each update. The Mac continued the private arrangement analysis.

## Response times

Each row covers 24 loads per version. Times are the median and worst delays in milliseconds from the scheduled input to the SwiftUI change.

| Input due | Earlier views | Revised views |
| --- | ---: | ---: |
| 4 ms after selection | 15.25 / 18.32 | 15.37 / 18.15 |
| First playback update | 11.63 / 16.06 | 11.10 / 16.60 |
| Second playback update | 4.87 / 17.08 | 4.43 / 13.15 |
| Third playback update | 4.98 / 6.33 | 5.07 / 6.06 |

Five revised responses exceeded 16.67 ms. All five used the 4 ms delay. That delay still needs work. All 24 early cues reached SwiftUI before transport commit.

Five first loads placed the input on the update that supplied the label in both versions. The median wait for the handler fell from 12.65 to 10.03 ms. The median response fell from 14.97 to 12.12 ms. One other first load put the label and cue together only on the older source. The comparison excludes it from this subgroup.

## Queue and transport

The first comparison had a longer median cue response with the revised views. It rose from 9.14 to 11.49 ms. The second comparison fell from 10.70 to 8.49 ms. The table combines both comparisons.

| Measure across 96 loads | Earlier views | Revised views |
| --- | ---: | ---: |
| Loads with a queue gap above 16.67 ms | 27 | 10 |
| Worst queue gap | 22.76 | 19.78 |
| Worst cue to handler | 14.94 | 12.83 |
| Worst cue to SwiftUI | 18.32 | 18.15 |
| Worst pending view mount | 8 | 8 |
| Worst opening return | 16 | 15 |
| Median transport commit | 39.68 | 38.83 |
| Worst transport commit | 45.14 | 46.80 |

All 192 loads kept the other deck playing in its loop. All retained the 168 sections and eight cues. The Mac reported zero missing frames, read misses and I/O errors. Each run released its buffers.

## Evidence and limits

The Mac used `9eacba614` and the patches beside the logs in `TestBuilds/r1190`. See `Revised` and `Original` for the first pair. See `Earlier` and `Current` for the second. The files `paired.txt`, `paired.py`, `appearance.py` and `report.py` contain the comparisons and checks. The restored source matches `current.patch`. Nine focused tests passed.

With a Mac replay window and playback updates, `TDJ_MIX_REPLAY_CUE` accepts `firstRefresh`, `secondRefresh` or `thirdRefresh`. The original values `1` and `phases` still require the input handler to run before commit.

Only the Mac test changed. The queue timer and SwiftUI observer cannot measure physical touch or displayed frames. The real 13-second interruption, both displays, audible continuity and the eight-hour set still need A10X verification after the hold.
