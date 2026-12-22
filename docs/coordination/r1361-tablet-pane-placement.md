# R1361 Place the live tablet panes independently

The live tablet keeps both deck layers mounted behind a fully expanded browser. The existing layout places the decks, divider and browser in one vertical stack. A single offset moves that stack when the browser covers the decks.

The trial places each pane at the same workspace coordinates. It uses the existing deck and browser sizes, clipping, input gates and dismissal actions. The layout applies to the tablet with an active deck in the two-deck workspace.

## Verification

The hosted render check compares the workspace below the toolbar in landscape and portrait. It captures the closed stop, the partly open browser, the expanded stop and the workspace after a load dismissal. One deck plays through each sequence.

The paired Mac replay uses the private 64-minute mix and the four-second peer loop. Each process walks 448 catalogue steps and makes one first load and three repeats. The replay waits 25 ms between highlight and selection. For each source reply, both layout orders run with the same 512-frame software callback and a cue due 4 ms after selection. The held source replies after 100 ms.

The replay measures host layout CPU before the first main-queue callback, native cue submission and the first changed headphone buffer. It also records the pending and full waveform mounts.

## First comparison

All eight render pairs matched pixel for pixel. The playing deck kept its playback phase, generation and source frame throughout each render sequence.

| Music reply and pair | Layout CPU before callback (ms) | First callback (ms) | First native cue (ms) | First changed headphone buffer (ms) | First full waveform (ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Immediate, first pair | 2.33 → 2.31 | 11.74 → 11.40 | 7.61 → 7.30 | 10.38 → 9.30 | 47.02 → 48.15 |
| Held, first pair | 2.33 → 2.37 | 11.88 → 12.07 | 7.77 → 7.97 | 15.96 → 8.67 | 122.05 → 123.55 |
| Immediate, reversed pair | 2.51 → 2.26 | 12.41 → 11.16 | 8.33 → 7.07 | 11.95 → 7.28 | 49.11 → 47.28 |
| Held, reversed pair | 2.31 → 2.43 | 11.59 → 11.49 | 7.48 → 7.39 | 15.80 → 10.31 | 121.61 → 124.31 |

The table lists the stack first and independent placement second. The first callback and waveform times start at selection. The cue times start at the cue deadline.

All first headphone buffers met 16.67 ms. The worst repeat improved from 21.81 to 19.83 ms. Late repeats rose from two to three of 12. The full waveform arrived 1.50 and 2.69 ms later in the two held first loads.

## Held-source recheck and decision

Two additional held pairs tested both layout orders. The trial had one late repeat and the stack had two. Across all six pairs, both layouts had four late repeats in 18 loads. The worst repeat was 24.54 ms with the stack and 19.83 ms with independent placement.

The first headphone buffer changed sooner in all six pairs, by 0.95 to 7.29 ms. The wait after native submission became shorter in every first load. The native command arrived sooner in three pairs and later in three. The host layout CPU before the first callback rose in all four held pairs by 0.04 to 0.16 ms. The first full waveform arrived later in four of the six pairs.

Keep the stack. The shorter wait for a software buffer improved the first cue in the replay. The trial gave mixed main-thread and waveform timings and the same number of late repeats. A10X scheduling and touch response remain open.

Four focused Release tests passed, with the render check running in two orientations. Across all 48 real loads, the peer matched 11,731,456 reference frames. Every load kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stream reported zero read misses, missing frames and I/O errors.

`TestBuilds/r1361` holds the render pairs, source patches, executable and fixture digests, and replay logs. The reported freeze and the eight-hour A10X acceptance test remain open.
