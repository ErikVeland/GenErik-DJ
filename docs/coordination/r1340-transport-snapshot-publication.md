# R1340 Keep the previous transport snapshot during publication

One [R1339 replay](r1339-deferred-artwork-paths.md#selection-replay) stopped after the catalogue scroll. The check asked for the playing deck's transport state and received no snapshot. The same replay passed on retry.

The render callback used one snapshot. It marked the snapshot unavailable while it updated the fields. A reader that used all its retries during that update returned no value. The headphone cue and waveform readers could also exhaust their retries.

The callback now writes to a second bank while readers can use the previous complete state. It publishes the next revision after it fills the bank. Readers retry if the revision changes during their read. The callback does not wait for readers. Each adaptive grid change updates both banks across two callbacks. The output frame and preparation checks keep their existing publication timing.

## Native Mac checks

The probe paused the writer after it updated deck A but before it published the new state. It then made 1,000 reads of each kind.

| Read during the pause | Control | Two banks |
| --- | ---: | ---: |
| Full snapshot | 0 | 1,000 |
| Headphone cue mask | 0 | 1,000 |
| Waveform position | 0 | 1,000 |

Every successful read returned the previous values. Both versions published the new state when the writer resumed. The adaptive grid test passed with and without Thread Sanitizer. It checked replacement and removal across successive publications. The existing scratch suite stopped at the same source position assertion on both versions.

An unmodified render probe ran two pairs in reverse order. Each run rendered 3,072 blocks of 512 frames with two loops playing. All four runs had the same PCM digest for master and headphones. Across the two runs per version, median callback time was 59.33 to 60.88 µs on the control and 60.04 to 62.88 µs with two banks. The 99th percentile was 67.46 to 77.71 µs on the control and 67.79 to 69.54 µs with two banks. Worst times were 182.88 and 132.25 µs respectively. The second bank added 19,792 bytes per transport engine on this Mac.

## Private mix replay

Both Release versions loaded the R1235 64-minute mix while the four-second peer loop played. Each process scrolled the saved catalogue in 448 steps before the first load. Each process made one first load and three repeats. The catalogue refresh used a 100 ms source hold. Ordinary dismissal used an immediate reply and reversed the order of the builds.

| First headphone signal | Control | Two banks |
| --- | ---: | ---: |
| Catalogue refresh with held reply | 25.65 ms | 25.76 ms |
| Ordinary dismissal with immediate reply | 25.13 ms | 25.72 ms |
| Cues over the 16.67 ms limit | 7 of 8 | 7 of 8 |

All 16 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 4,084,736 frames against the independent peer loop. The stream counters recorded zero read misses, missing frames and I/O errors. The longest scheduled render interval was 13.32 ms. Three focused Release tests also passed.

`TestBuilds/r1340` holds the source, the pause injection, the binary digests and the result logs. It includes the first build and source-open failures under the sandbox. The local retries passed. The R1339 capture did not record the exact publication interval. The original A10X freeze, late selection cues and physical response remain open.
