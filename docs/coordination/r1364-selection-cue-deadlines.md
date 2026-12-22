# R1364 Measure cue response through the pending deck and waveform handoff

[R1363](r1363-pending-section-canvas.md) measured the headphone signal with the cue due 4 ms after selection. `TDJ_MIX_REPLAY_SELECTION_CUE_MS` sets the deadline in the fixed cue mode with clocked audio. The default stays at 4 ms. The test keeps the same checks for the native command, rendered headphone samples, loaded waveform and playing peer loop.

## Replay

All runs use the same direct Music load command and private 64-minute mix. The Mac walks 448 catalogue steps before the first load. The browser either closes at selection or settles closed for 350 ms before selection. Each process makes one first load and three repeats.

The cue falls due at 4, 12, 20 or 28 ms. The immediate source reply lets the load and waveform handoff proceed. A separate run holds the reply for 100 ms to isolate pending layout while the peer deck plays its four-second loop. The test renders 512-frame software buffers and compares the master samples against an independent peer render.

## Mac results

Each cell lists the dismissal route first and the already-closed route second. Signal times start at the cue deadline. Each route and deadline has four loads.

| Music reply | Cue due (ms) | First changed buffer (ms) | Worst repeat changed buffer (ms) | Cues over 16.67 ms |
| --- | ---: | ---: | ---: | ---: |
| Immediate | 4 | 21.17 / 24.45 | 21.62 / 18.25 | 3 / 2 |
| Immediate | 12 | 10.03 / 11.77 | 16.79 / 17.94 | 1 / 1 |
| Immediate | 20 | 34.33 / 11.86 | 17.29 / 18.06 | 2 / 1 |
| Immediate | 28 | 16.54 / 17.41 | 12.45 / 13.39 | 0 / 1 |
| Held | 4 | 20.28 / 11.97 | 19.03 / 28.18 | 2 / 2 |
| Held | 12 | 5.83 / 11.33 | 8.53 / 14.39 | 0 / 0 |
| Held | 20 | 5.24 / 3.53 | 9.09 / 8.48 | 0 / 0 |
| Held | 28 | 7.50 / 9.59 | 11.46 / 8.04 | 0 / 0 |

## Two response windows

At 4 ms, nine of 16 cues missed 16.67 ms. All nine reached the native queue before the deck load request. At least one eligible software buffer had already rendered in each case.

With an immediate reply and dismissal at selection, the first 20 ms cue took 25.43 ms to reach the native queue. The headphone buffer changed at 34.33 ms after the cue deadline. A 26.36 ms queue interval began at 19.20 ms from selection. The Mac used 25.69 ms of main-thread CPU in that interval. The deck requested the load at 19.22 ms. The transport request followed at 45.37 ms and the loaded waveform mounted at 49.31 ms. All eight 20 ms cues met 16.67 ms with the reply held.

Eleven of the 15 late cues reached the native queue before the deck load request. The other four fell due after the first callback and after the deck load request. Each reached the native queue within 0.07 ms of the transport request, before the loaded waveform mounted. These four occurred with immediate replies, two in each browser state.

## Main-thread profiles

Two separate Time Profiler runs used the 20 ms cue with dismissal at selection. The first cue with an immediate reply waited 19.74 ms for its handler. The first headphone buffer changed at 24.82 ms. The main thread spent 12 of 18 running samples in SwiftUI graph work and six in Core Animation commits. Four samples included host layout. Sample categories can overlap.

The held reply moved the deck-to-transport work later. That interval took 20.32 ms in the first immediate load and 20.20 ms in the first held load. The held cue handler ran 0.68 ms after its deadline, during the wait for the source reply. The graph and layer work still ran when the reply arrived.

Keep the deadline setting for comparisons. Check early pending layout and the deck-to-transport interval independently. A 4 ms cue alone can miss delays after the first main-queue callback.

## Verification scope

Four focused Release tests passed. All 64 timed and eight profiled loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The software master matched 17,069,056 peer frames. The stream reported zero read misses, missing frames and I/O errors.

`TestBuilds/r1364` holds the source and input digests, test binary, raw logs and Instruments traces. The Mac uses simulated inputs and software buffers. The reported freeze, physical A10X response and eight-hour acceptance remain open.
