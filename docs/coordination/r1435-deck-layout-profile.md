# R1435 · Measure view work on each deck during Music selection

[R1433](r1433-selection-phase-profile.md) placed most of the wait before host layout in the SwiftUI graph update. The [R1434](r1434-deck-handle-track-read.md) trial shortened some callbacks and delayed others. This probe measures which deck evaluates during the wait and how much CPU the measured functions use.

## Method

The Mac replay walks 448 catalogue steps, loads the private 64-minute R1235 mix and repeats the load three times. Deck B keeps its four-second loop. The source reply is immediate. The cue falls due 4 ms after selection. The existing 512-frame buffer and 16.67 ms limit apply.

One Release executable runs with the probe on and off. The partly open and closed conditions run in both orders. The expanded condition runs with the probe on first. The probe records elapsed and main-thread CPU time for deck, header, waveform, browser and dock view functions. It records the dimensions proposed to each deck. It saves the measurements after the load. These intervals measure direct view construction. SwiftUI graph processing, layout and drawing outside the measured functions remain outside those totals.

## Results

Each cell lists the observed range. The first host layout time starts at selection. The CPU column sums the timed functions that completed before that layout call.

| Browser | First layout on first load | First layout on repeats | Direct view CPU before layout | Playing deck geometry before layout |
| --- | ---: | ---: | ---: | ---: |
| Partly open | 25.78 to 26.78 ms | 25.99 to 28.60 ms | 1.50 to 2.07 ms | 8/8 loads |
| Closed | 19.75 to 20.85 ms | 16.75 to 18.42 ms | 0.68 to 0.82 ms | 0/8 loads |
| Expanded | 18.86 ms | 13.87 to 19.10 ms | 0.39 to 0.72 ms | 0/4 loads |

In every partly open load, the new 1,004 × 335-point proposal reached both decks once before host layout. The playing deck and its dock stack used 0.96 to 1.38 ms of measured CPU. When the browser was fully expanded or closed, only the incoming deck evaluated among the measured views in that interval. The expanded result agrees with the earlier [playing deck redraw check](r1128-library-dismissal.md).

At the later transition from deck request to transport request, the incoming deck geometry and both dock stacks evaluated in every profiled load. The playing deck geometry stayed idle. The measured functions used at most 0.83 ms of CPU. That wait reached 28.72 ms with the probe on and 28.84 ms with it off, both with the browser already closed.

The [archived fine profile](r1433-selection-phase-profile.md) contains one of the measured functions in 67 of 982 samples before first layout. In the new replay, the slowest partly open first callback was 42.49 ms with the probe off and 39.10 ms with it on. The slowest repeat was 42.77 and 44.85 ms. These runs measure where work occurs. Use ordinary replays to compare candidate changes.

## Verification

Eleven focused cases passed for empty deck space, pending waveform height and resize during a delayed Music load. All 40 private loads kept the exact source opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 9,558,016 stereo frames. Streaming reported zero read misses, missing frames and I/O errors. All 40 headphone buffers exceeded the 16.67 ms limit.

The replay narrows the next check to work between the measured view evaluations in the first graph update and at transport handoff. The temporary probe stays in `TestBuilds/r1435` with its patch against `d09b321b`, binary digest, settings, raw logs and summaries. Physical touch, audible playback and the reported A10X freeze remain open.
