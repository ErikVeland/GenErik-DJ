# R1437 · Separate the open utility controls from the closed handle

The [R1436 trial](r1436-deck-utility-strip.md) shortened the later handoff and delayed the first early cue in three closed-browser pairs. This trial keeps the existing mount timing. It moves the open strip's fit-or-scroll layout and optional Cue preference into one child view. The Release binary symbols confirm that the handle's view type contains the child view type. The fit-or-scroll layout belongs to that child.

## Replay

The Mac walks 448 catalogue steps before loading the private 64-minute R1235 mix. It makes one first load and three repeats per process while deck B keeps its four-second loop. The Music reply is immediate. The cue falls due 4 ms after selection or 5 ms after the deck request. The 512-frame buffer and 16.67 ms limit apply. Each browser and cue condition runs in both build orders.

The table gives the slowest result in each group, with the current code followed by the trial. Full waveform times start at selection. Headphone buffer times start at the cue deadline.

| Browser and cue | First full waveform | First headphone buffer | Repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: |
| Closed, deck request | 74.12 → 75.98 ms | 31.40 → 27.96 ms | 25.77 → 19.63 ms | 7/8 → 3/8 |
| Partly open, deck request | 74.34 → 76.05 ms | 22.65 → 24.44 ms | 16.69 → 16.62 ms | 3/8 → 2/8 |
| Closed, selection | 72.19 → 76.14 ms | 27.31 → 31.76 ms | 32.91 → 33.96 ms | 8/8 → 8/8 |
| Partly open, selection | 82.95 → 81.47 ms | 47.68 → 44.23 ms | 51.06 → 50.17 ms | 8/8 → 8/8 |

With the cue tied to the deck request, late buffers fell from 10 of 16 to five of 16. Both closed-browser first buffers finished sooner. With the cue tied to selection and the browser closed, the first buffer took 6.17 and 4.45 ms longer in the two orders. The first full waveform also arrived later in both of those pairs.

## Verification and decision

Thirteen focused cases passed for empty and pending decks, browser resize, replacement and the preview handoff. Seven render cases passed on each build. Of 30 image pairs, 24 matched byte for byte. The six differences were in hosted captures and changed any 8-bit colour channel by at most two steps. The iOS SDK parsed the trial Swift file.

All 64 private loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 15,339,008 stereo frames. Streaming recorded zero read misses, missing frames and I/O errors.

Keep the current utility pane because the first closed-browser cue after selection took longer in both orders. `TestBuilds/r1437` holds the patch against `5ef006ff`, compiled symbols, binary and fixture digests, settings, render captures and replay logs. The reported freeze, physical touch and audible playback on A10X remain open.
