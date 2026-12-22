# R1359 Measure buffer cadence after the browser closes

Four repeat loads missed the headphone cue deadline in the final R1358 Mac replay. Each native command entered the queue within 12.18 ms. The next changed headphone buffer took a further 8.53 to 9.97 ms. [R1358 browser stop](r1358-tablet-browser-stop.md)

The Mac replay now supports an explicit 256- or 512-frame software buffer. The default stays at 512 frames, which matches the saved A10X build 418 report. At 48 kHz, those buffers cover 5.33 and 10.67 ms. The test keeps the captured audio span at 131,072 frames for both sizes. [R1329 selection cue](r1329-selection-clocked-cue.md)

The diagnostic records the first render start after the cue deadline and the number of buffers that finish before the native command enters the queue. It measures CPU time on the trial renderer's thread, outside the independent reference render and audio comparison.

## Verification

Each process walks 448 catalogue steps and loads the same private 64-minute mix four times. Selection follows a 25 ms highlight wait. The peer headphone cue falls due 4 ms after selection. The comparison reverses the run order for each Music reply schedule. The held reply waits 100 ms.

The replay checks the peer master against an independent render at the same buffer size. It checks the headphone signal before and after the command, including the settled level. The timing limit stays at 16.67 ms from the cue deadline.

## Paired results

| Measure | 512 frames | 256 frames |
| --- | ---: | ---: |
| Worst first native submission | 7.90 ms | 9.81 ms |
| Worst repeat native submission | 13.45 ms | 12.55 ms |
| Worst first signal change | 17.79 ms | 14.20 ms |
| Worst repeat signal change | 24.91 ms | 17.49 ms |
| Signal changes over 16.67 ms | 6/16 | 2/16 |
| Worst wait from native submission to signal change | 11.87 ms | 6.52 ms |
| Worst repeat time to the audible or quiet threshold | 27.20 ms | 44.74 ms |
| Longest gap between render starts | 13.32 ms | 6.67 ms |
| Highest trial renderer CPU time per buffer | 0.193 ms (1.8%) | 0.139 ms (2.6%) |

The table measures the signal change at the end of its first buffer. The renderer CPU percentages use each size's nominal buffer period.

The native queue accepted all eight commands for late signal changes within 16.67 ms. For the two 256-frame misses, submission took 11.85 and 12.55 ms. Three buffers had already finished after the deadline in each case. Faster main-thread dispatch would let the renderer apply the command in an earlier buffer.

The threshold check waits for a reference sample at the threshold for audibility. In the 44.74 ms case, the cue turned off and the signal changed in the 12.73 ms buffer. The peer reference first reached the threshold in the 44.74 ms buffer. The trial met the quiet threshold in that same buffer.

## Verification scope

Four focused Release tests passed. The default 512-frame path also passed four real loads with cadence reporting disabled. One repeat signal change exceeded the deadline at 18.43 ms.

Across all 36 loads, the peer matched 8,808,704 reference frames. Every load kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stream reported zero read misses, missing frames and I/O errors.

`TestBuilds/r1359` holds the source and fixture digests, test executable and logs. The diagnostic runs only in the Mac test. Main-thread work around dismissal and pending presentation, the reported iPad freeze and eight-hour A10X acceptance remain open.
