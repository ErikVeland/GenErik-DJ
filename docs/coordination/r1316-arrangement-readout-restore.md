# R1316 · Compare when saved arrangement readouts appear

The [R1314 cue replay](r1314-cue-deadline-witness.md) found several milliseconds between native submission and SwiftUI observation on the first load. A playback refresh publishes the arrangement header, waveform hints and ending cue. The saved sections and cue bank can arrive first.

The trial uses the same readout calculation when a current saved arrangement first arrives. It updates the decks that hold that recording and have a matching playback generation. The arrangement read, transport commit and cue restore still use their usual order. Both modes run in one Release binary.

The probe records when the saved sections and header first notify their observers. Both events mark state changes on the main thread. The separate cue observer supplies the response measurement.

## Matched Release replay

Each process walked 448 catalogue steps, refreshed the catalogue during loading, and made one first load and three repeats. Deck A loaded the private R1235 64-minute mix while deck B played a four-second loop. The cue was due 18 ms after transport commit. Run order reversed for immediate replies and for replies held for 100 ms.

| Measure | Header on playback refresh | Header with saved sections |
| --- | ---: | ---: |
| Section notification to header notification | 16.52 to 17.76 ms | 0.36 to 0.46 ms |
| First cue deadline to handler | 9.15 to 12.11 ms | 14.14 to 19.48 ms |
| First native submission to SwiftUI cue observation | 7.21 to 7.47 ms | 2.12 to 2.51 ms |
| Worst immediate first cue response | 19.59 ms | 21.99 ms |
| Worst held first cue response | 18.85 ms | 21.62 ms |
| Worst immediate first queue gap ending after commit | 18.11 ms | 28.16 ms |
| Worst held first queue gap ending after commit | 20.16 ms | 27.78 ms |

On the existing path, the header notification followed cue handler entry by 0.14 to 0.16 ms across all four first loads. The earlier header reduced the wait after native submission but increased the wait for the handler in all four pairs. Three first native submissions exceeded 16.67 ms with the earlier header. All four met the limit on the existing path. Each mode had three late first SwiftUI cue responses and zero late repeat responses.

Host layout overlapped 2.88 to 4.26 ms of the first handler wait with the existing timing and 4.00 to 4.70 ms with the earlier header. Keep the existing timing to give the cue handler earlier access to the main queue.

## Held-source profiles

Two separate Time Profiler runs used main threads 5558255 and 5560303. The cue handler waited 11.51 ms with the existing timing and 17.75 ms with the earlier header. The first cue responses took 19.70 and 20.00 ms.

| Main-thread samples during the handler wait | Header on playback refresh | Header with saved sections |
| --- | ---: | ---: |
| Running | 11 | 16 |
| SwiftUI graph update | 4 | 9 |
| Host layout | 4 | 4 |
| Core Animation commit | 10 | 10 |
| Layer display | 5 | 5 |

The counts exclude 0.5 ms at each endpoint. Categories can overlap. After handler entry, the wait for SwiftUI observation included seven graph samples on the existing path and one with the earlier header. The samples locate the work in time.

## Verification scope

All 32 timed loads and eight profiled loads retained the exact source opening, four-second peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Four focused Release timing and load stage checks passed in the trial and restored builds. The repository check found the same ten broken links in the historical Traktor notes.

`TestBuilds/r1316` holds the trial patches, replay inputs and results, and the Instruments traces. The offscreen Mac replay used simulated cues and offline audio. The reported 13-second freeze and eight-hour physical A10X acceptance remain open.
