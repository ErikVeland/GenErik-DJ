# R1469 · Compare how the tablet browser moves

An expanded browser keeps the deck pair at its closed height. The current layout moves a stack that contains the decks, the browser handle and the retained browser. The trial places those three parts at the same positions in the live tablet workspace. The browser retains its size, content and input gates.

## Workspace checks

The Mac captured the closed, expanded, partly open and dismissed browser in landscape and portrait. All eight images matched pixel for pixel. The peer kept its playing state, generation and source frame. Six focused tests passed across 15 cases. The iOS SDK parsed the changed view.

The mounted Load slider check dismissed the browser during a held drag. Releasing the old contact left Deck A and the prep list empty. A new drag loaded the recording after reopening. Deck B kept playing with the same generation.

## Private mix replay

The control uses R1468 source (`438a7d99`). Each run walked 448 catalogue steps. The mounted Load slider made one first load and three repeats. The peer played a four-second loop. The mounted headphone cue fell due 4 ms after selection. The test kept the 512-frame buffer and the 16.67 ms limit.

Each cell shows control followed by trial in milliseconds. The display gaps overlap selection through transport commit. First layout measures the time from selection to the first host layout.

| Browser and order | First layout | First display gap | Worst repeat display gap | First full waveform | First headphone buffer | Worst repeat headphone buffer |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Expanded, control first | 17.24 → 17.42 | 23.95 → 31.98 | 25.58 → 30.38 | 82.46 → 82.17 | 28.20 → 29.49 | 35.45 → 40.77 |
| Expanded, trial first | 16.89 → 15.78 | 24.38 → 21.47 | 29.82 → 28.53 | 77.66 → 71.28 | 34.72 → 28.33 | 46.24 → 29.37 |
| Partly open, control first | 31.78 → 34.88 | 47.86 → 46.77 | 50.82 → 42.33 | 93.18 → 106.69 | 50.60 → 53.03 | 53.79 → 48.47 |
| Partly open, trial first | 32.68 → 28.85 | 48.77 → 39.13 | 46.18 → 52.68 | 94.00 → 92.07 | 51.10 → 48.28 | 53.64 → 57.02 |

First-layout CPU time ranged from 3.30 to 5.19 ms. The first cue arrived sooner at both heights when the trial ran first. It arrived later at both heights when the control ran first. All 32 cues missed the deadline. Every cue reached the first available render block after native acceptance.

All 32 loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 8,364,544 stereo frames with zero streaming faults.

Keep the current layout. The cue deadline, reported freeze and physical A10X response remain open.

The local evidence includes captures, the tested patch, executable digests and replay logs. See `TestBuilds/r1469`.
