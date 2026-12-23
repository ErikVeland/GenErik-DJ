# R1526 · Measure main-thread CPU before the pending deck mounts

[R1525](r1525-waveform-publication-journal.md) found a later first headphone cue in both held-reply pairs. This check separates CPU work from waiting. It uses the two archived Release binaries and the same private R1235 replay.

## Mac scheduler capture

Both runs loaded the saved mix from the partly open browser. Each made one first load and three repeats while the other deck played a four-second loop. Music held its reply for 100 ms. Time Profiler and Thread Activity ran together.

| First load | Control R1524 | Candidate R1525 |
| --- | ---: | ---: |
| Pending view mount after selection | 10.72 ms | 12.23 ms |
| First host layout start after selection | 11.99 ms | 13.72 ms |
| Main CPU before first host layout | 11.99 ms | 13.46 ms |
| Main thread blocked before first host layout | 0 ms | 0.24 ms |
| First headphone signal from cue deadline | 19.22 ms | 25.09 ms |

Both first loads used the Super core class through the first layout. The main thread spent 0.26 ms off CPU before layout on the candidate. SwiftUI graph work appeared in all 12 control samples and 12 of the 13 candidate samples before layout. Core Animation commits appeared in three of four samples after layout return in each run.

Main CPU is the sum of running and interrupted time in the scheduler trace. The callback clocks measure software output on the Mac.

## Repeat the same binary without Instruments

Two more runs used the exact R1525 executable and unchanged settings. The first callback took 42.61 and 23.66 ms. Main CPU accounted for 42.51 and 23.65 ms. The first headphone signal arrived at 46.95 and 21.96 ms. That span exceeds the first-cue difference in either earlier held pair.

All 16 loads kept the playing deck sample-exact across 4,245,504 stereo frames, with zero streaming faults. All 16 early cues exceeded 16.67 ms. The profiled candidate recorded one software render interval as long as 19.37 ms.

## Load report

The native load report now records main-thread CPU time from selection to pending mount. It reads the thread clock at selection and again when the pending view mounts. The value covers all main-thread work in that interval. Comparing it with elapsed time can separate active work from waiting during a future device trace.

Three focused Mac Release tests passed. They cover pending mount, touch timing and stale waveform ownership. A second pending mount kept the first CPU measurement. The iOS SDK parsed the changed application source.

The Mac replay verified the new field with four held-reply and four immediate-reply loads. It recorded 10.05 to 26.48 ms of main CPU before pending mount. The elapsed interval exceeded the CPU value by less than 0.06 ms. All eight loads kept 2,136,064 peer stereo frames sample-exact with zero streaming faults. All eight early headphone signals exceeded 16.67 ms.

The reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1526` holds the traces, exact source patch, binary digest, replay settings and logs. The repository check reports the same ten historical archive links as the control.
