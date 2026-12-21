# R1239 · Test stationary decks during browser dismissal

The [retained browser replay](r1237-browser-replay.md) put the repeat-load cost in first layout. This trial kept both decks and the dock at the top of the workspace. It moved the browser and handle together. The deck sizes and browser positions followed the same geometry. The hidden deck controls retained their input and accessibility gates.

Six focused Mac tests passed. The hosted checks covered both deck headers, dock visibility and the playing deck's transport state. The minimised view also passed in landscape and portrait.

## Retained mix comparison

The first two pairs started with the expanded browser. The control ran first in pair 1 and last in pair 2. A separate pair started with the browser closed. Every process measured one first load and 15 repeat loads. Each run used the same file, saved preparation, open hotcue pads, scheduled 4 ms headphone cue and four-second loop on the other deck. The Mac file cache could stay warm between processes.

| Browser and measure | Pair 1 control / trial | Pair 2 control / trial |
| --- | ---: | ---: |
| Expanded, worst repeat layout | 17.50 / 16.70 ms | 15.66 / 16.69 ms |
| Expanded, worst repeat queue gap through commit | 20.08 / 18.81 ms | 17.73 / 18.90 ms |
| Expanded, repeats over 16.67 ms through commit | 8 / 5 | 7 / 8 |
| Expanded, first-load queue gap after commit | 21.62 / 17.12 ms | 21.49 / 21.23 ms |
| Expanded, worst repeat cue observer response | 17.81 / 16.07 ms | 14.84 / 16.37 ms |

The paired median layout difference was −0.13 ms in the first order and +0.37 ms in the reverse order. In the closed pair the worst repeat queue gap through commit rose from 16.25 to 16.70 ms. The trial also added one closed repeat over 16.67 ms. The first-load gap after commit stayed above 20 ms in the reverse order and in the closed pair.

Both builds completed their replays. All 96 paired test loads kept the full waveform, 168 sections, eight cues and the peer loop. The offline renderer reported zero read misses, missing frames and I/O errors. Both builds released their stream buffers at shutdown.

The results support keeping the current layout. The trial patch, archived test binaries, SHA-256 checks, test logs and per-run measurements are in `TestBuilds/r1239`. The first-load gap after transport commit is open. Compare its endpoints with waveform and section publication. The reported 13-second freeze and A10X acceptance remain open.
