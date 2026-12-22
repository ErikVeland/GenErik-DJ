# R1400 Place the dock controls in one layout

[R1399](r1399-split-dismissal-replay.md) sampled the dock during the partly open browser resize. The trial places its four buttons per deck and the crossfader in one SwiftUI layout. It uses the existing control rectangles and keeps the scroll view, button actions, loading rings and grouped borders.

## Layout checks

Both focused Mac loading-ring tests passed. Eight workspace captures matched pixel for pixel in landscape and portrait. They covered the closed, expanded, partly open and dismissed browser. The three idle and loading dock captures also matched. The grouped dock matched at 346 and 692 points high. The iOS SDK parsed the changed source.

## Private R1235 comparison

Each process walks 448 catalogue steps before opening the private mix once and repeating the load three times. The browser starts closed or half open. The other deck keeps its four-second loop. The cue falls due 4 ms after selection or 5 ms after the deck request. Each pair runs in both orders with the existing 16.67 ms limit and 512-frame software buffers.

The table gives the worst queue gaps through writes and the worst first-load full waveform times across both orders. The existing layout comes first in each cell.

| Browser and cue | First gap | Repeat gap | First full waveform | Late headphone buffers |
| --- | ---: | ---: | ---: | ---: |
| Half open, after selection | 38.96 → 41.34 ms | 46.26 → 41.54 ms | 78.89 → 82.86 ms | 8/8 → 8/8 |
| Closed, after selection | 27.44 → 28.94 ms | 27.45 → 27.31 ms | 71.55 → 74.41 ms | 8/8 → 8/8 |
| Half open, after deck request | 38.59 → 36.96 ms | 46.42 → 43.05 ms | 74.95 → 72.09 ms | 3/8 → 3/8 |
| Closed, after deck request | 33.77 → 33.50 ms | 28.02 → 27.46 ms | 72.61 → 72.38 ms | 5/8 → 6/8 |

For the selection cue with the browser half open, the first callback arrived 2.38 and 7.14 ms later in the two orders. The worst repeat callback arrived 0.39 and 9.75 ms sooner. The deck-request cue gained one timely first load with the browser half open. Each browser position added one late repeat buffer. The native queue accepted every repeat command within the deadline in those runs.

All 64 loads retained the exact file opening, 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 15,318,528 stereo frames. The replay recorded zero read misses, missing frames and I/O errors.

## Decision

Set aside the dock layout trial. It preserved the rendered workspace and shortened some repeat gaps. It delayed both half-open first callbacks in the selection comparison and added late repeat cues in the handoff comparison. `TestBuilds/r1400` holds the trial patch, executable and fixture digests, captured pixels and timing logs. The reported freeze and physical A10X response remain open.
