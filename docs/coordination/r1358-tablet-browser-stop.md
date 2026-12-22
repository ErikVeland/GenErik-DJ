# R1358 Observe the closed stop separately from browser motion

The tablet browser retains its catalogue and song details at the closed stop. Both features observe the panel to detect a stop change. That dependency also notifies them when the panel moves during a drag.

The trial publishes the closed stop separately. It updates the signal only when the extent reaches zero and the drag has ended, or when the panel leaves that state. The workspace can still observe the extent on every move.

## Verification

The model check covers viewport setup, a cancelled pull, an opening and a return to the closed stop. It observes both the stop signal and the drag position.

The Mac replay walks the private catalogue in 448 steps while the other deck plays its four-second loop. It uses the existing drag methods to move the closed panel up to 96 points and back in 24 steps. It counts catalogue request evaluations during those steps. The CPU timer covers the panel update and the host layout call.

Each process then opens the browser and loads the private 64-minute mix four times. The peer headphone cue falls due 4 ms after selection. One Release executable compares both observation paths. The offscreen Mac replay uses software audio buffers.

## Paired results

The control evaluated the catalogue request on every panel move. Across all six trials, the count fell from 144 to zero. The panel reached every requested extent and returned to the closed stop. Both modes still exposed changes at the stop.

| Mix load and Music reply | Worst panel update and layout CPU (ms) | First callback (ms) | First changed headphone buffer (ms) | Late buffers per four loads |
| --- | ---: | ---: | ---: | ---: |
| Rapid, held, first pair | 18.43 → 21.38 | 11.87 → 11.88 | 12.26 → 16.49 | 1 → 1 |
| Rapid, immediate, first pair | 17.79 → 17.34 | 12.59 → 12.21 | 17.16 → 10.17 | 3 → 2 |
| Longer wait, immediate | 17.57 → 20.25 | 19.43 → 20.05 | 19.46 → 17.80 | 2 → 1 |
| Rapid, held, reversed pair | 19.90 → 18.01 | 11.55 → 13.81 | 17.01 → 11.44 | 3 → 1 |
| Rapid, immediate, reversed pair | 18.18 → 23.46 | 11.53 → 17.51 | 14.11 → 16.23 | 2 → 1 |
| Rapid, immediate, recheck | 23.24 → 18.45 | 11.39 → 14.21 | 10.21 → 14.01 | 2 → 1 |

The table gives the panel observation path followed by the scoped signal. Callback times start at selection. The headphone buffer times start at the cue deadline. The highest panel layout CPU increased in three pairs and fell in three. The longest synchronous panel update used 23.46 ms on the trial and 23.24 ms on the control.

The first callback rose by 5.98 ms in the reversed immediate pair and by 2.83 ms in its recheck. Late headphone buffers fell from 13 to 7 of 24. The worst first changed buffer fell from 19.46 to 17.80 ms. The worst repeat fell from 23.79 to 20.92 ms.

All 48 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 12,409,344 reference frames. The stream reported zero read misses, missing frames and I/O errors.

## Source and visual check

The final workspace layout reads the panel geometry directly. Only the browser request and retained song details use the separate stop signal.

Apple Vision returned the same compute error in the trial, an isolated retry and the archived baseline. The existing header check still requires a successful recognition result. The focused model and replay checks run independently.

Four final focused tests passed across seven cases. They checked stop observation, browser dismissal ownership, the playing deck and pending waveform height. The iOS SDK parsed the changed source.

The exact final source passed 12 rapid selections with the private mix. The first callback took 11.73 to 12.10 ms across the three processes. All three first headphone buffers met 16.67 ms. Four repeat buffers exceeded it, with a maximum of 21.79 ms. The playing deck matched 2,948,096 reference frames with zero stream read errors.

`TestBuilds/r1358` holds the patches, executable and fixture digests, and replay logs. The repository check reported the same ten historical broken links. The reported freeze, physical gestures and the eight-hour A10X test remain open.
