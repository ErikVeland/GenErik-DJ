# R1219 · Trace the deck request through the playback task

The [previous replay](r1218-pending-overview.md) found long queue gaps across both requests. A temporary Mac trace measured the load function, SwiftUI updates, task start and the wait for the previous load. It recorded main thread CPU time separately. The trace used 32 loads with pads open and 32 with pads closed.

| Interval in ms | Open median | Closed median |
| --- | ---: | ---: |
| Waiting for the scheduled playback task to start | 12.494 | 7.538 |
| Main thread CPU during that wait | 12.446 | 7.450 |
| Waiting for the previous playback task | 0.004 | 0.003 |
| Deck request to transport request | 12.860 | 7.886 |
| Transport request to commit | 15.502 | 13.281 |

The app queued the task in about 0.3 ms. SwiftUI rebuilt the incoming header, action pane and tempo fader before the task ran. With pads open it also built the row on all 32 loads. The playing deck rebuilt its Play button. All trace points ran on the main thread. The trace did not instrument the decoder or the audio callback.

## Compare the changes

The timed runs excluded the probe. Each pair used the same 64-minute mix, a four-second loop on B, tablet panels and the saved library. They rotated highlighted and unselected rows and two load commands. Each version ran first and second. A late cue or long queue gap exceeded 16.67 ms. A cue measures the time from its due time to the SwiftUI change callback.

The first trial kept pad labels and removed the touch surfaces while waiting. The original had 47 long gaps and six late cues in 96 loads. The trial had 63 long gaps and eight late cues. More delays occurred at selection.

The second trial kept the row and disabled all controls together. It cancelled held contacts through the input gate. Long gaps fell from 53 to 39 in 96 loads. Late cues rose from two to seven. The worst gap took 30.99 ms.

## Keep the row and disable the buttons separately

The third version keeps the row mounted when the deck already has a track. The input gate cancels held pads. Each standard button checks the pending selection on its own deck. The hidden row accepts no touches and exposes no accessibility actions. An empty deck keeps the original spacer while waiting.

All 14 focused Mac tests passed. On both decks, the hidden row kept eight registered touch surfaces and showed no pad pixels. The test registered a simulated hold with the gate. Hiding the row ended the hold. The row returned with the same saved cues.

Eighteen of 24 existing deck images matched exactly. The other six differed by at most one colour step in 255.

The comparison used 384 matched loads per version. Two batches tested early input. Two more staggered the cue across the handoff. The 20 ms cue improved in both staggered batches.

| Cue due after selection | Loads per version | Original late | Revised late | Original median | Revised median |
| --- | ---: | ---: | ---: | ---: | ---: |
| 4 ms | 240 | 8 | 12 | 12.92 ms | 13.02 ms |
| 12 ms | 48 | 0 | 0 | 4.80 ms | 4.66 ms |
| 20 ms | 48 | 28 | 4 | 17.04 ms | 13.20 ms |
| 28 ms | 48 | 0 | 1 | 9.76 ms | 8.42 ms |

| Measure in ms | Original median | Revised median | Original 95th | Revised 95th | Original worst | Revised worst |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Deck request to transport request | 13.35 | 10.52 | 16.26 | 13.44 | 21.81 | 45.64 |
| Main queue gap | 15.78 | 15.76 | 20.18 | 19.34 | 24.77 | 50.85 |
| Cue due to SwiftUI callback | 12.50 | 12.26 | 17.55 | 16.22 | 22.57 | 26.29 |
| Pending view mounted | 7 | 7 | 9 | 9 | 14 | 13 |
| Source opening returned | 15 | 15 | 18 | 19 | 20 | 26 |
| Transport commit | 49.30 | 44.96 | 55.40 | 54.19 | 63.35 | 99.84 |

The revision had 114 loads with long gaps and 17 late cues. The original had 146 and 36. The worst gap and the early cue count increased. Keep acceptance open.

The worst gap began 18.67 ms after selection in load 21 of `runAgainNewEarlyCycle0early17.log`. The file read ended at 4 ms. The deck request came at 23.97 ms and the transport request at 69.61 ms. The trace cannot attribute this individual delay to a specific view. Measure the thread CPU time across the full gap.

## Check the recording

Every load kept the audio identity, full deep result, grid, corrected key, 168 sections and eight cues. The offline renderer reported zero missing frames, source read misses and I/O errors.

The first combined report expected all 388,443 waveform bins immediately. Five first loads per version still had a 50-bin preview at the check. All other loads showed the full waveform. The revised report records this distinction.

Twelve separate single loads checked the parked deck without another selection. Six started with the preview. All six notified the view when the full waveform arrived. All 12 finished with 388,443 bins. Check both displays, held pads, physical cue response and audible output on A10X after the hold.

## Evidence

Private logs in `TestBuilds/r1219` use 3b3ca2f13 and the patch beside each log. See `trace.patch`, `phase-report.txt`, `Trial-paired.txt`, `Gate-paired.txt`, `buttons.log`, `buttons-pixels.txt`, `combined.txt` and `runPark*.log`. The alternating runs checked each test binary against its saved checksum. The original binary matches the final R1218 source.
