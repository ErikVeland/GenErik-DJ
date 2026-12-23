# R1432 · Compare the dock button edge renderer

[R1430](r1430-handoff-layer-activity.md) found 14 dock layers marked for display between the pending view and the first queue callback. Eight paint layers match the resized button bounds. The trial draws each ungrouped dock button's edge as a gradient with a stroke mask. The face and edge use the existing bevel colours.

## Comparison

Each Mac process walks 448 catalogue steps before it loads the private 64-minute R1235 mix. It then repeats the load three times beside the four-second peer loop. The cue falls due 4 ms after selection or 5 ms after the deck request. The existing 16.67 ms headphone-buffer limit applies.

The layer inventory runs separately from the timing checks. It records layers marked for display after host layout. The dock render check captures the idle dock and the dock with one or two loading decks.

## Layer and render checks

In all four partly open loads per build, one host layout pass fell between the pending view mount and the first queue callback. The current dock marked eight paint layers and six glyph layers for display. The trial marked six glyph layers in that pass.

Each of the three paired dock renders differs in 4,128 pixels out of 168,960. The differences stay within three points of the button perimeters. The largest 8-bit colour channel difference is seven.

## Timing

Across the three partly open pairs with a cue due 4 ms after selection, the trial first reached the cue handler 0.96 ms sooner, 2.21 ms later and 6.70 ms later. The first affected headphone buffer finished 2.43 and 10.48 ms later in the two slower pairs.

The table gives the slowest values in each group. Each cell lists the current renderer followed by the trial. Callback and waveform times start at selection.

| Browser and cue deadline | First callback | Repeat callback | First full waveform | Late headphone buffers |
| --- | ---: | ---: | ---: | ---: |
| Partly open, 4 ms after selection | 37.71 → 39.89 ms | 46.67 → 42.61 ms | 76.95 → 76.86 ms | 12/12 → 12/12 |
| Partly open, 5 ms after deck request | 40.36 → 37.38 ms | 44.52 → 42.79 ms | 75.87 → 73.09 ms | 4/12 → 4/12 |
| Closed, 4 ms after selection | 27.17 → 28.55 ms | 29.29 → 28.52 ms | 75.05 → 74.60 ms | 8/8 → 8/8 |

## Verification and decision

Five focused Mac tests passed across 12 cases. They cover the idle and loading dock, Reduce Motion, browser dismissal and resize during a Music load. The iOS SDK parsed both trial source files.

All 72 private loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 17,277,952 stereo frames. Streaming reported zero read misses, missing frames and I/O errors.

Keep the current renderer because the first cue after selection took longer in two of the three partly open pairs. Physical touch, audible output and the reported A10X freeze remain open.

`TestBuilds/r1432` holds the trial patch against `1664bb27`, executable and fixture digests, paired renders and replay logs. It also holds the interrupted build that placed the mask in the shared bevel modifier.
