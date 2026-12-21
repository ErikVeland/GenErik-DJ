# R1241 · Skip empty section paths during the first waveform draw

The [first-load trace](r1240-first-load-trace.md) found that the overview used the 50-bin opening when the deck published 168 sections. The trial skipped clips and fills for sections with empty waveform paths.

The partial overview had identical bitmap bytes with four or 168 colour regions at 1×, 2× and 3×. The waveform margin and partial-end checks also passed. An earlier clipped-section test produced the same five 1× pixel mismatches on the control and trial.

## Retained mix comparison

Each process loaded the same 64-minute mix once, then repeated the load three times. The other deck played a four-second loop. Both versions ran first for each browser state across the pairs. Times are in milliseconds.

| Browser and run order | First gap after commit, control / trial | Worst repeat gap through commit, control / trial |
| --- | ---: | ---: |
| Closed, control first | 19.64 / 20.65 | 14.94 / 15.50 |
| Closed, trial first | 22.28 / 16.93 | 15.74 / 13.64 |
| Expanded, control first | 17.74 / 20.98 | 17.13 / 18.27 |
| Expanded, trial first | 21.30 / 21.39 | 18.07 / 17.03 |

All 32 loads kept the 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. Both builds released their playback sessions at shutdown.

The first gap grew in three of four pairs. The app keeps its original drawing code. Sample the main-thread stacks in this gap. Look for layout or graphics work beyond the measured draw closures. The reported 13-second freeze and A10X acceptance remain open.

The trial patch against `1be5664c`, test logs, binary digests, replay settings and `comparison.txt` are in `TestBuilds/r1241`.
