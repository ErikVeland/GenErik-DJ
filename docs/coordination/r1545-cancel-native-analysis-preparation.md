# R1545 · Stop native Music queue preparation on cancellation

Play starts performance protection and cancels the native analysis owner. The task could still scan the workspace, reconcile Music sources and sort every job after cancellation.

Queue preparation now checks cancellation before it runs and during file checks, source matching, job collection and sorting. It publishes the queue only after those steps finish. The queue uses the same source matching as the public reconciliation reader.

## Private catalogue probe

The Mac Release probe uses 7,208 R1235 catalogue entries and 6,036 workspace tracks. A normal run prepares six batches with 7,093 jobs in the first pass. The probe cancels one request before the worker can start it. It cancels another at its first progress report. It records how long preparation continues after each cancellation.

| Condition | Before | After |
| --- | ---: | ---: |
| Normal preparation | 438 to 475 ms | 446 to 470 ms |
| Cancel before worker starts | 433 to 442 ms | 0.061 to 0.145 ms |
| Cancel during file scan | 436 to 456 ms | 0.045 to 0.050 ms |

The baseline produced six batches after each cancellation. The candidate produced none. Both versions agreed on the exact job order with zero or two loaded tracks.

## Play path

The offline replay loads the authorised 64-minute mix and sets a four-second loop. It holds queue preparation at its first progress report, then triggers Play. A second model renders the same loop for comparison.

Play cancelled the analysis owner in both runs. The baseline took 416 ms and returned six batches. The candidate returned in 1.75 ms with no batches. Both runs matched 32,768 stereo frames against the independent loop. The mix retained 388,443 waveform bins, 168 sections and eight cues.

## Focused verification

Ten focused Mac Release tests passed for cancellation, matching, resume, coverage and fallback loading. The iOS SDK parsed the changed source. A separate test for an uncooperative provider stalled in both builds. It starts playback before it waits for the analysis provider.

All eight mounted mix loads restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 2,117,120 stereo frames with zero stream faults. All eight early cues exceeded 16.67 ms.

`TestBuilds/r1545` holds the source patch, binary digests, queue measurements, job order checks and replay logs. The repository check found the same ten historical broken links. The reported freeze, physical A10X acceptance and eight-hour set remain open.
