# R1431 · Keep hotcue touch surfaces through the first Music load

[R1430](r1430-handoff-layer-activity.md) found nine new backing layers at the first pad-row mount. This trial keeps the row mounted while the deck's hotcue flag is on. An empty deck still reserves zero height for the row.

Each slot keeps a touch surface while its content switches between a button and a held cue. The held cue enables the surface. The button path uses the existing set, recall or delete action. The existing row gate hides the pads and cancels contacts during a pending selection.

## Comparison

The Mac replay walks 448 catalogue steps before it loads the private 64-minute R1235 mix. It repeats the load three times beside a four-second peer loop. The cue falls due 4 ms after selection or 5 ms after the deck request. The existing 16.67 ms headphone-buffer limit applies.

Separate runs use the [layer inventory](r1430-handoff-layer-activity.md) to check which backing layers appear. Timing comparisons use the inventory disabled.

## Layer activity

In the closed-browser inventory, the first layout between the deck request and transport creates nine pad-cell backing layers on the current path and zero on the trial. New workspace layers in that pass fall from 56 to 19. Repeat loads show 19 on both paths.

The first selection pass creates 27 additional layers in the trial. These are nine colour shapes, nine shape layers and nine plain layers. The layers are hidden or have zero-area bounds. This pass occurs before the first queue callback.

## Cue and waveform timing

The table shows the slowest first load in each group. Each cell lists the current path followed by the trial. Callback and waveform times start at selection. Headphone times start at the cue deadline.

| Browser and cue deadline | First callback | First full waveform | First headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: |
| Closed, 5 ms after deck request | 28.03 → 29.66 ms | 71.96 → 68.31 ms | 27.61 → 24.59 ms | 5/8 → 5/8 |
| Partly open, 5 ms after deck request | 38.58 → 37.92 ms | 74.47 → 70.15 ms | 22.94 → 14.80 ms | 3/8 → 1/8 |
| Closed, 4 ms after selection | 29.08 → 27.98 ms | 76.39 → 67.88 ms | 28.47 → 33.20 ms | 8/8 → 8/8 |
| Partly open, 4 ms after selection | 37.46 → 39.20 ms | 76.81 → 76.82 ms | 42.15 → 37.84 ms | 4/4 → 4/4 |

For the cue tied to the deck request, the worst first wait to transport fell from 27.12 to 21.61 ms with the browser closed. With the browser partly open, it fell from 21.19 to 17.08 ms.

For the early closed-browser cue, both trial first buffers ended later, by 3.98 and 4.73 ms. Native cue submission occurred 1.49 and 0.35 ms sooner. The extra wait occurred after native submission in these two runs.

## Verification and decision

Seven focused Mac tests passed across 16 cases. Both decks kept their empty waveform height and cancelled held pads on replacement. Three paired render tests passed across eight cases per build. All six pending-header images matched pixel for pixel. The broader deck render stopped with a Vision error and local disk errors. The T5 retry encountered the same failures. The iOS SDK parsed both trial source files.

All 64 private loads kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 15,311,360 stereo frames. Streaming recorded zero read misses, missing frames and I/O errors.

Keep the current pad row because both early closed-browser headphone responses took longer. Physical touch, audible output and the reported A10X freeze remain open.

`TestBuilds/r1431` holds the trial patch against `afd90f60`, executable and fixture digests, renders, failed render logs and paired replay results.
