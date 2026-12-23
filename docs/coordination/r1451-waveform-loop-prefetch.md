# R1451 · Keep waveform strip prefetch stable during Loop In edits

The scrolling waveform requested strips using the exact Loop In frame. Moving Loop In could cancel and restart the task while it still needed the same strips. It could also restart the task when the loop entry was already within the five-strip preparation window.

The trial uses the loop-entry tile only when it adds strips to that window. Edits within the same tile keep the existing task. Crossing a tile boundary updates the request if the loop needs different strips. The visible loop overlay still uses the exact Loop In and Loop Out frames.

Five focused Swift tests passed. They cover request identity, reused neighbouring strips, pixel retention during loop jumps, strip spacing and exact loop marker positions. The iOS SDK parsed the changed production files.

## Private mix replay

The Mac replay walks the R1235 catalogue for 448 steps, then loads the saved 64-minute mix once and repeats it three times. The other deck plays its four-second loop. The cue falls due 4 ms after selection. The replay keeps the 512-frame software buffer and 16.67 ms limit.

The first comparison uses the archived R1449 control and the candidate. The two executables use the same replay code and differ in which tests they link. All 32 loads reopened the exact mix, 388,443 waveform bins, 168 sections and eight cues. The peer matched 7,942,144 stereo frames with zero streaming faults. Thirty-one of 32 early headphone buffers missed the limit.

With the browser partly open, the first headphone buffer took 6.96 ms and 10.87 ms longer in the two candidate runs. The longest selection-to-commit display gap on those first loads increased by 3.25 ms and 4.14 ms. With the browser closed, the first headphone buffer arrived sooner in both candidate runs.

## Matching test target recheck

The recheck rebuilt the control with the same focused test source list and repeated the partly open runs in both orders. Each cell gives the control result followed by the trial result. Display times measure the longest interval within selection to commit. Headphone times start at the cue deadline.

| Run order | First load display gap | Longest repeat display gap | First headphone buffer |
| --- | ---: | ---: | ---: |
| Control first | 36.83 → 38.63 ms | 47.56 → 44.56 ms | 40.19 → 39.00 ms |
| Trial first | 37.01 → 40.73 ms | 46.43 → 48.58 ms | 44.08 → 45.99 ms |

All 16 recheck loads reopened the exact source and complete saved preparation. The peer matched 3,989,504 stereo frames with zero streaming faults. All 16 early headphone buffers missed the limit. The phase checks passed for all 48 display windows in the recheck.

Set aside the trial. It kept the request key stable during Loop In edits within a tile. The largest display gap on the first load grew in both recheck pairs. The reported freeze and physical A10X response remain open.

`TestBuilds/r1451` holds the source patch, build scopes, executable digests and private timing checks.
