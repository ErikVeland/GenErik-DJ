# R1457 · Restore the full overview on a repeat Music load

The app prepared the full index when it read a saved waveform from disk. A repeat load could reuse the waveform after the drawing cache dropped its index. It then published the bins without preparing that index. [R1454](r1454-saved-overview-index.md)

The focused Mac regression reproduced the gap. The private 64-minute mix also reproduced it while the source reply waited. The first overview used 128 of 388,443 saved bins. It matched zero of 1,024 ranges against the full index.

The repeat load now uses the retained bins to prepare the missing index on the existing waveform worker. It publishes the bins after preparation. A ready index still allows immediate publication. Audio opening runs independently, and the current selection keeps ownership of the preview.

With the source held, the revised repeat overview used all 388,443 bins and matched all 1,024 ranges. Cold loads and repeat loads with a ready index also matched every range. The repeat check removed the saved waveform file from its test copy before rebuilding the index.

Seven focused Mac tests passed across 12 cases. They cover the repeat overview, cancellation, replacement at the same Music revision and the transition to the incoming track clock. The iOS SDK parsed both changed source files.

## Two-deck replay

The Mac walked 448 catalogue steps before one first load and three repeats of the private mix. The other deck played its four-second loop. The cue fell due 4 ms after selection. The 512-frame software buffer and 16.67 ms cue limit stayed in force.

Each cell gives the control followed by the change. Display gaps measure the longest interval inside selection to transport commit. All times are in milliseconds.

| Browser and run order | First display gap | Longest repeat display gap | First headphone buffer | Longest repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: |
| Partly open, control first | 30.71 to 32.52 | 59.03 to 47.64 | 22.51 to 39.66 | 57.91 to 48.38 |
| Partly open, change first | 37.25 to 35.06 | 47.39 to 39.15 | 43.47 to 34.76 | 52.41 to 44.18 |
| Closed, control first | 32.02 to 22.48 | 28.25 to 28.32 | 29.22 to 12.56 | 32.28 to 29.53 |
| Closed, change first | 30.34 to 32.60 | 30.31 to 29.62 | 17.82 to 35.43 | 37.08 to 33.36 |

All 32 loads reopened the full waveform, 168 sections and eight cues. The peer matched 7,954,944 stereo frames with zero streaming faults. Late headphone buffers fell from 16 of 16 to 13 of 16. First-load timing changed direction between run orders. One closed-browser run with the change recorded an 18.47 ms software render interval after writes finished.

The recheck used the same closed-browser order. The longest software render intervals were 13.31 ms for the control and 13.28 ms for the change. All eight loads matched the peer loop for another 1,979,392 stereo frames. All eight headphone buffers missed the limit.

Keep the complete repeat overview. The early cue deadline, reported freeze and physical A10X response remain open.

The local evidence in `TestBuilds/r1457` includes the source and executable digests, regression results, private overview check and replay logs.
