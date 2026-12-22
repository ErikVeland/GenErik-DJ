# R1365 Compare stable content values for the deck drawers

[R1364](r1364-selection-cue-deadlines.md) reproduced a cue wait between the deck and transport requests. One main-thread sample included `SlidingDeckPanel` inside the deck layout. The FX and mixer drawers stored closures that captured that surrounding layout.

The trial passes each drawer its content view as a value. The drawers keep their existing identity, dimensions, animation, input gates and contact cancellation. The mixer uses the same binding for the EQ or filter selection.

## Replay

The Mac uses the R1364 direct Music command after a 448-step catalogue walk. Each process loads the private 64-minute mix once and repeats it three times. The other deck stays in a four-second loop. The replay compares the rendered master with an independent peer loop at 512 frames per buffer.

With an immediate reply, the cue falls due at 4, 20 or 28 ms. A separate comparison at 112 ms holds the reply for 100 ms. This places the cue near the later deck handoff. Both browser states use the same load command. The pair order alternates. The 4 ms recheck reverses the order within each browser state.

## Handoff measurements

Each cell gives the control first and the trial second. The native and headphone times start at the cue deadline.

| Browser and reply | Cue due (ms) | First deck to transport (ms) | First native cue (ms) | First headphone buffer (ms) | Worst repeat headphone buffer (ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Dismissal, immediate | 20 | 21.64 → 21.48 | 3.06 → 3.07 | 12.38 → 11.68 | 20.61 → 15.83 |
| Already closed, immediate | 20 | 23.56 → 23.47 | 3.79 → 2.37 | 11.54 → 7.66 | 20.53 → 6.13 |
| Dismissal, immediate | 28 | 23.01 → 19.92 | 16.13 → 11.85 | 20.16 → 18.72 | 13.84 → 11.21 |
| Already closed, immediate | 28 | 22.42 → 19.01 | 9.68 → 8.74 | 16.71 → 17.23 | 15.71 → 10.78 |
| Dismissal, held | 112 | 23.17 → 24.48 | 14.78 → 14.75 | 17.46 → 16.69 | 12.15 → 18.93 |
| Already closed, held | 112 | 22.42 → 23.31 | 16.65 → 13.61 | 17.01 → 14.93 | 15.66 → 14.20 |

At 20 ms, the trial removed one late repeat in each browser state. At 28 ms, both immediate replies had a shorter deck-to-transport interval and both first cues still exceeded 16.67 ms. Both held-source handoffs took longer. The trial added one late repeat during dismissal and removed one late first cue with the browser already closed.

## Pending layout at 4 ms

In the first dismissal pair, the first callback grew from 12.97 to 17.81 ms. Main-thread CPU time rose from 12.96 to 17.79 ms. The first native cue took 8.87 ms with the control and 13.72 ms with the trial. The first changed headphone buffer rose from 10.10 to 20.80 ms. Both native commands reached the queue before the deck load request.

With the browser already closed, the first headphone buffer fell from 19.61 to 19.21 ms. The worst repeat rose from 18.96 to 22.18 ms. Late repeats rose from one to two of three.

The dismissal recheck again delayed the first callback. It rose from 14.96 to 19.49 ms, and main-thread CPU time rose from 14.93 to 19.46 ms. The first changed headphone buffer rose from 16.22 to 18.50 ms. Both dismissal pairs added a late first cue at 4 ms. The closed-browser recheck had one late repeat in each version.

Across all 40 loads per version, late cues fell from 15 to 14. At 4 ms, they rose from nine to ten of 16. Set aside the drawer change because the first dismissal regression recurred in both run orders.

## Verification scope

Ten focused Release tests passed. They covered hosted deck geometry, the retained mixer and contact cancellation. The iOS SDK parsed the changed source. The standalone preview stopped in the Mac launch path and produced no additional snapshots.

All 80 real-mix loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The software master matched 18,958,848 peer frames. The stream reported zero read misses, missing frames and I/O errors.

`TestBuilds/r1365` holds the trial patch, source and input digests, executables, raw replay logs and the preview diagnostic. The reported freeze, physical A10X response and eight-hour acceptance remain open.
