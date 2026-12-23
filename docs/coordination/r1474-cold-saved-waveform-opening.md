# R1474 · Show the saved opening before the overview index is ready

A cold Music load reads and verifies the saved waveform before it builds the complete overview index. The detail could stay empty until both steps finished.

When 128 saved bins cover the default view, the detail can draw those verified bins while the index builds. It uses the saved timing and the existing opening renderer. The overview waits for the full index. Touch input waits for the incoming deck. A replacement recording or cancelled load clears the temporary detail.

## Held source and index

The offline Mac probe holds the Music reply and the overview worker. It uses the saved R1235 mix and the four-second loop on the other deck. The cold detail had 128 bins by 7.23 ms after selection. The overview still had zero bins. The detail stayed available through 196,608 stereo frames of exact peer audio while both waits continued.

The early detail matched the full saved waveform pixel for pixel in a 1,024 × 200 point render. The complete overview then matched all 1,024 reference ranges. Return after a track swap and return after index eviction also matched all 1,024 ranges. The probe matched 589,824 stereo frames in total with zero streaming faults.

Four focused Release Mac tests passed across 11 cases. They cover the held index, source replacement, cancellation, exact saved preparation and browser dismissal. The iOS SDK parsed all four changed application files.

## Mounted browser comparison

The control uses application source `aeac9ed2`. Each run walks 448 catalogue steps before loading the mix once and repeating the load three times. The replay uses the mounted Load slider while the peer plays its four-second loop. The cue falls due 4 ms after selection. The software buffer stays at 512 frames and the cue limit stays at 16.67 ms.

Each cell shows the control followed by the change in milliseconds. The display columns use intervals that overlap selection through transport commit.

| Browser and order | First display gap | Worst repeat display gap | First full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Partly open Songs, control first | 44.49 → 40.29 | 42.44 → 44.69 | 103.02 → 94.36 | 52.58 → 46.29 | 41.94 → 49.83 |
| Partly open Songs, change first | 52.11 → 45.85 | 50.79 → 53.60 | 112.24 → 96.70 | 50.76 → 49.62 | 46.86 → 51.08 |
| Expanded native playlist, control first | 47.43 → 36.88 | 43.79 → 45.63 | 105.63 → 81.77 | 48.20 → 40.57 | 51.60 → 49.00 |
| Expanded native playlist, change first | 38.29 → 25.58 | 51.73 → 51.50 | 85.70 → 68.85 | 42.37 → 24.24 | 51.72 → 50.20 |

Three of four first loads published the saved opening before the full waveform. The fourth advanced without a separate opening update. The first full waveform arrived sooner in all four pairs. The slowest repeat Songs cues arrived later. All 32 cues exceeded 16.67 ms. Each reached the first available native render block after acceptance.

All 32 loads restored the exact audio, 388,443 bins, 168 sections and eight cues. The peer loop matched 8,428,544 stereo frames with zero streaming faults.

A separate four-load replay applied detail and overview contacts before transport accepted the new track. Both contacts kept the outgoing playhead in place. The peer matched another 1,049,600 stereo frames.

The reported freeze and physical A10X response remain open. `TestBuilds/r1474` holds the source patch, executable digests and local replay evidence.
