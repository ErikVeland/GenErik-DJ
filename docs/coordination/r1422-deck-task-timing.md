# R1422 Measure the wait before the transport task starts

[R1421](r1421-closed-browser-opacity.md) shortened some dismissal callbacks. The later cue tied to the deck request still missed its deadline. This check measures the interval from the deck request to the transport request. It records elapsed time and main-thread CPU time on the same load.

## Checks

One Release Mac executable compares the same path with the probe on and off. The probe records the playback refresh, the track pin, the published deck state and the end of the header update. It also records entry to the transport task, the return from the previous load and the release of the pending waveform. The replay checks the order and thread before it prints the results.

Each process walks 448 catalogue steps, opens the private R1235 mix and repeats the load three times. The peer deck keeps its four-second loop. The Music reply is immediate, with the browser partly open or already closed. The cue falls due 5 ms after the deck request. Each mode runs first once per browser position. The 512-frame software buffers keep the 16.67 ms cue deadline.

Three focused Mac tests passed across eight cases. They cover saved cue reads during file work, browser resize during a Music load and the cue anchor. The iOS SDK syntax check passed.

## Deck-to-transport timing

The table gives ranges across both traced run orders. CPU time counts all work on the main thread between the header update and task entry. The measured host layout calls are part of that CPU time.

| Browser at selection | Load | Deck request to transport | Header update to task entry | Main-thread CPU during the wait |
| --- | --- | ---: | ---: | ---: |
| Partly open | First | 21.43 to 21.46 ms | 20.70 to 20.91 ms | 20.50 to 20.64 ms |
| Partly open | Repeat | 12.14 to 13.72 ms | 11.81 to 13.35 ms | 11.63 to 13.08 ms |
| Closed | First | 23.47 to 30.11 ms | 22.93 to 29.29 ms | 22.63 to 28.92 ms |
| Closed | Repeat | 16.45 to 18.76 ms | 16.03 to 18.30 ms | 15.87 to 18.09 ms |

The wait before task entry took 96.63 to 97.73 percent of the traced interval. The synchronous deck update up to header release took at most 0.77 ms. The playback refresh took at most 0.26 ms. The previous load returned within 0.01 ms after task entry. The pending waveform release took less than 0.08 ms.

The timed host layout calls accounted for 2.20 to 5.51 ms of CPU within the wait. Earlier profiles found SwiftUI graph updates and Core Animation commits between the deck and transport requests. Attribution to individual views remains open. [R1381](r1381-deck-request-cue.md)

## Cue response and audio

The first deck-to-transport interval without the probe was 21.02 to 21.26 ms with the browser partly open. It was 26.45 to 28.88 ms with the browser closed. The closed-browser trace had more spread. The native queue accepted each cue 0.04 to 0.11 ms after the transport request, across both probe modes and browser positions.

The software headphone buffer missed 16.67 ms in 8 of 16 untraced loads and 6 of 16 traced loads. The slowest first buffer took 34.22 ms with the probe and 24.58 ms without it. Keep untraced runs as the timing baseline.

All 32 loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 7,663,616 stereo frames with zero read misses, missing frames or I/O errors. The longest software render gap was 13.32 ms.

## Decision

Keep the production path. The measured delay persists after the header update and with the browser already closed. Focus the next deck handoff check on work that runs before the queued task. The reported freeze, physical A10X response and eight-hour set remain open.

`TestBuilds/r1422` holds the source and fixture digests, probe patch, test logs and timing summaries. The first test compile failed because the assertion macro tried to mutate its argument. The corrected test captures that value before the assertion.
