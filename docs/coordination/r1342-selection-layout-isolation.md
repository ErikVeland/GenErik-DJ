# R1342 Compare selection with the browser already closed

The R1341 profiles put the first cue wait in SwiftUI, host layout and Core Animation. This replay checks how much work remains when the workspace is already visible. It opens the saved R1235 catalogue and walks 448 scroll steps. Both cases then load the 64-minute mix through the direct Music command, with the four-second peer loop running. The closed case settles for 350 ms with the workspace visible before selection.

The replay now accepts both selection states with the catalogue walk. The original detail-row route remains available. The initial attempt with the archived binary stopped at the old input check. The saved log records that result separately.

## View evaluations before the first queue callback

The trial reused the two-deck tablet views when their models and geometry matched. One Release executable ran each browser state with and without reuse. Both versions ran first once in each condition. Every process made one first load and three repeats. The provider held the source reply for 100 ms, and the peer headphone cue fell due 4 ms after selection.

| Evaluations per load | Dismiss at selection | Already closed |
| --- | ---: | ---: |
| Workspace geometry | 1 | 0 |
| Browser body | 0 | 0 |
| Incoming deck content | 1 | 1 |
| Playing deck content | 0 | 0 |

Both versions returned these counts in all 32 loads. Both deck workspace wrappers recorded zero evaluations in the measured interval. The host layout timings and the profiler record later work on the existing view tree.

## Cue and audio results

| Worst measure | Dismiss at selection, control | Dismiss at selection, trial | Already closed, control | Already closed, trial |
| --- | ---: | ---: | ---: | ---: |
| Selection to first queue callback | 20.23 ms | 21.49 ms | 20.09 ms | 20.84 ms |
| First changed headphone buffer | 26.64 ms | 23.74 ms | 23.46 ms | 21.99 ms |
| Repeat changed headphone buffer | 24.73 ms | 26.90 ms | 22.58 ms | 20.19 ms |
| Cues over 16.67 ms | 8 of 8 | 5 of 8 | 4 of 8 | 5 of 8 |

The trial submitted the first cue later in both dismissal pairs. The waits rose from 13.10 to 13.47 ms and from 16.06 to 17.28 ms. The earlier changed buffer in those pairs reflects when the next render ran. The worst repeat buffer during dismissal arrived 2.17 ms later in the trial.

All 32 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The master matched 8,002,560 stereo frames against the independent peer loop. The stream counters recorded zero read misses, missing frames and I/O errors.

## Main-thread profiles

Two separate Time Profiler runs used the control path. Both processed one first load and three repeats. For the first load in each run, the selection and pending mount ran on main thread 259. The provider requested the source on workers 87299 and 94211. The source replied on workers 5123 and 94467, respectively.

| First load | Dismiss at selection | Already closed |
| --- | ---: | ---: |
| Selection to provider request | 0.23 ms | 0.33 ms |
| Selection to pending mount | 12.14 ms | 15.93 ms |
| Selection to source reply | 101.97 ms | 102.53 ms |
| Main queue interval at the cue deadline | 16.93 ms | 21.54 ms |
| Cue deadline to main-thread handler | 12.77 ms | 17.36 ms |
| Handler wait samples in graph, host layout or layer work | 11 of 12 | 17 of 17 |

In the closed run, one sample included the deck header. The first host layout started at 16.45 ms and used 3.26 ms of main-thread CPU. The main thread started the cue handler while the source worker still waited. All eight profiled loads matched the audio and preparation checks. The peer loop matched 1,980,416 stereo frames.

## Decision

Set aside the deck reuse trial. The view counts stayed the same and the first native command arrived later in both expanded pairs. Keep the paired replay. It shows the cue delay persists during the pending deck update with the browser already closed.

The final Release bundle passed three focused tests and 12 more loads. It ran the direct command with the browser expanded and already closed, then ran the original highlighted-row command. All 12 loads passed the audio and preparation checks. The master matched 2,888,192 stereo frames. The first callback took 20.85 ms with the browser already closed. The original A10X freeze and physical response remain open. `TestBuilds/r1342` holds the source patches, binary digests, profiles and replay logs.
