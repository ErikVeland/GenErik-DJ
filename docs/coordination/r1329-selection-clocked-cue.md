# R1329 Measure the headphone cue during track selection

The saved A10X reports show a long gap at selection, before the Music request. The clocked replay previously measured the next control window, after transport commit. [A10X stages](r1232-display-stages.md) and [clocked replay](r1326-clocked-headphone-cue.md)

The Mac test now accepts the fixed selection cue with the clocked renderer. It starts capture during the existing window settle so it can verify the headphone state before the cue. The test keeps the cue due 4 ms after selection. It records the deadline on a worker, main-thread handling, native submission, the first changed headphone buffer and SwiftUI observation. The 512-frame blocks at 48 kHz match the saved build 418 stereo master report.

The comparison uses the private 64-minute mix, the four-second peer loop and 448 catalogue scroll steps. It compares ordinary dismissal with an immediate refresh of the saved catalogue after dismissal. Each process loads the mix four times. The pairs reverse order for an immediate reply and a reply held for 100 ms.

## Matched Release results

| Worst first-load time | Immediate, ordinary | Immediate, refresh | Held, ordinary | Held, refresh |
| --- | ---: | ---: | ---: | ---: |
| Selection to pending mount | 12.56 ms | 17.37 ms | 12.98 ms | 17.09 ms |
| Selection to first main-queue callback | 18.92 ms | 28.29 ms | 19.42 ms | 27.45 ms |
| Cue deadline to native submission | 14.78 ms | 24.14 ms | 15.23 ms | 23.25 ms |
| Cue deadline to changed headphone buffer | 15.45 ms | 28.08 ms | 22.27 ms | 25.21 ms |
| Cue deadline to SwiftUI report | 38.26 ms | 48.71 ms | 25.12 ms | 30.50 ms |

The first native submission took longer in all four refresh comparisons. It exceeded 16.67 ms in all four first loads with the refresh. All four ordinary first submissions met the limit. The first headphone buffer exceeded it in one ordinary run and all four refresh runs. All 32 SwiftUI reports exceeded 16.67 ms.

The held-source requests started within 0.33 ms of selection. The replies arrived after 100.70 to 103.09 ms. All 16 held-source headphone buffers changed before the reply. The four held first cues expose the work during dismissal and pending presentation before the decoder starts. Across both reply schedules, host layout overlapped up to 7.36 ms of the first cue's wait for the handler.

All 32 loads kept the peer loop, the exact opening, 388,443 waveform bins, 168 sections and eight cues. Every replay matched the stereo master against its independent peer reference for a total of 8,303,616 frames. The longest scheduled render interval was 13.32 ms. The source counters reported zero read misses, missing frames and I/O errors.

## Main-thread work during the cue wait

Two separate Time Profiler runs held the source reply for 100 ms. The first main-thread handler waited 14.27 ms with ordinary dismissal and 21.92 ms with the refresh. The profile counted running samples from the cue deadline to handler entry and excluded 0.5 ms at each end. Categories can overlap.

| Samples during the first handler wait | Ordinary | Refresh |
| --- | ---: | ---: |
| Main thread running | 13 | 21 |
| SwiftUI graph, host layout or Core Animation | 12 | 21 |
| SwiftUI graph flush | 8 | 13 |
| Host layout | 4 | 7 |
| Core Animation commit | 5 | 9 |

The ordinary trace sampled the pending deck. The refresh trace sampled the browser list and detail pane. These samples place browser and deck work inside the cue wait.

## Verification scope

Four focused Release tests passed. The two profiled runs and two post-commit regression runs also passed the complete mix and peer checks. The Mac replay measures software buffers and SwiftUI observation. Physical touch, display scan-out, the reported freeze and eight-hour A10X acceptance remain open.

`TestBuilds/r1329` holds the matched run logs, Instruments traces, source and binary digests, and the saved build 418 report digest.
