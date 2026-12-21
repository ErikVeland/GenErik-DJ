# R1242 · Sample the first queue gap after transport commit

The [earlier trace](r1240-first-load-trace.md) found that the deck published saved sections during the first gap after commit. The measured waveform draws accounted for about 1.6 ms of main-thread CPU. This Mac profile samples the rest of the interval.

Each process made one first load and three repeats with the same 64-minute mix. The other deck played a four-second loop. The Mac ran both browser orders. The test sent a timing marker after each measured interval. The analysis matched it to the queue log and excluded 0.5 ms at each endpoint.

| First load | Gap after selection, ms | Main samples | SwiftUI graph flush | Core Animation commit | Waveform draw |
| --- | ---: | ---: | ---: | ---: | ---: |
| Closed first | 64.52 to 83.04 | 17 | 7 | 10 | 2 |
| Expanded second | 65.16 to 86.13 | 14 | 7 | 7 | 2 |
| Expanded first | 65.01 to 87.07 | 20 | 8 | 11 | 1 |
| Closed second | 60.01 to 81.70 | 16 | 7 | 9 | 2 |

SwiftUI updated the view graph before Core Animation laid out and displayed layers. The two phases accounted for 66 of the 67 running samples. The waveform draw samples fall within the layer commit counts. The remaining stack showed `savePerformance()` looking up file metadata while the deck installed saved section cues.

First-load gaps lasted 18.52 to 22.06 ms. Repeat gaps lasted 9.73 to 17.12 ms. Three repeat gaps crossed transport commit. All 16 profiled loads retained the full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors.

Instruments sampled running stacks at 1 ms intervals. Counts indicate the work in the interval and do not give exact costs. The unprofiled closed control had a 20.31 ms first gap. The first launch attempt targeted a test bundle and failed. The four captures used the SwiftPM test host.

The test marker stayed in the trace patch. See `TestBuilds/r1242` for the marker, binary digest, captures, exact stack windows and `profile-summary.txt`. The reported 13-second freeze and the A10X display and touch checks remain open.
