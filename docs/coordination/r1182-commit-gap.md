# R1182 · Keep the displayed track stable when playback accepts it

The Mac measured the longest queue interval that ended after transport commit. Across 376 earlier loads, 40 of these intervals exceeded 16.67 ms. All 40 crossed commit. None overlapped the explicit write flush. The same pattern occurred in 21 of 48 more loads without a scheduled cue.

## Separate the transport update

When the engine accepted a load, the model published the prepared track a second time. This cleared its cache. Both the track reader and the load identifier reader received a change for the same track and identifier.

The model now keeps a separate playback generation for each load. The transport observes this generation. A reload still gives the track a new identity. A held gesture cannot control the replacement.

The first change kept the identifier stable. A test with no waveform still refreshed the track. The reader scheduled a task that returned the empty input. The model now skips that task when the track has neither a saved reference nor waveform bins.

All 35 focused checks passed. They included late acceptance, a failed replacement, edits during loading, repeated selections and recovery of a missing waveform file.

## Compare the same mix

The Mac used [the 64-minute mix](r1177-prepared-mix.md), its saved library and a four-second loop on the other deck. Each run used the highlighted Music row. The cue runs scheduled a headphone cue 4 ms after selection. The second pair ran in reverse order.

| Queue interval across or after commit | Cue before | Cue after | No cue before | No cue after |
| --- | ---: | ---: | ---: | ---: |
| Above 16.67 ms in 48 loads | 27 | 12 | 21 | 8 |
| Median in ms | 16.88 | 15.46 | 16.40 | 15.00 |
| 95th percentile in ms | 18.78 | 18.13 | 19.47 | 17.74 |
| Worst in ms | 20.08 | 18.90 | 20.96 | 18.53 |

All 20 remaining long intervals crossed commit. The worst cue response rose from 17.48 to 17.51 ms. The worst commit rose from 41.85 to 42.41 ms. The worst pending mount rose from 8 to 9 ms.

## Vary the cue time

Another 40 loads per route scheduled the cue at 4, 12, 20 or 28 ms. All 80 cue changes reached SwiftUI before commit. One interval that ended after commit exceeded 16.67 ms.

| Worst time in ms | Highlighted row | Saved ID |
| --- | ---: | ---: |
| Pending mount | 9 | 8 |
| Opening returned | 16 | 14 |
| Cue to handler | 12.57 | 10.82 |
| Cue to SwiftUI | 19.78 | 15.82 |
| Queue gap through commit | 17.53 | 17.69 |
| Queue gap across or after commit | 17.04 | 16.24 |
| Transport commit | 48.64 | 45.27 |

The worst cue response for saved IDs improved since [the previous run](r1181-native-waveform-repair.md). The highlighted row took longer. The slowest cue was due at 12 ms. Check the work between the first layout and the transport request.

All 176 loads with the change kept the other loop playing and retained 168 sections and eight usable cues. The offline renderer reported no missing frames, read misses or I/O errors. All four runs released their stream buffers.

The Mac timer requested service every 8 ms. It measured queue intervals in an offscreen window. A frame at 60 Hz lasts 16.67 ms. These results cannot establish display timing or physical input response. The 13-second stall remains unexplained. Check both displays, input and audible output on the A10X after the hold.

## Evidence

The private directory `TestBuilds/r1182` uses `41aaa9699`. See `pre.log` for the original failure and `pin.log` for the observation macro build error. The intermediate check in `pin2.log` still saw one track update. The final check used `noEmpty.patch`. See `noEmpty.log`, `comparison.txt` and `timing.txt`.
