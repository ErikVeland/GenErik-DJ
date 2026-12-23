# R1442 · Compare prepared waveform strips during a deck resize

The tablet raster cache used the full tile size as its key. When browser dismissal changed deck height, the detail view switched to its preview while it prepared new strips. The [scrolling Mac replay](r1441-scrolling-waveform-replay.md) exercises that same renderer.

The trial presents a complete set of prepared strips while the worker builds the new height. It fits the old strips to the new vertical bounds. The source, visible span, horizontal sampling, section colours and display scale must match. Once every visible strip is ready at the new height, the raster switches to that set. It then releases the previous images.

The focused check covers an interrupted resize, a return to the original height and a stale render. It also checks that width and audio changes reject the old images. The layer keeps the strip crop and horizontal position when its height changes.

## Private mix replay

The Mac compares the archived R1441 executable with the trial. Each run walks 448 catalogue steps and loads the private 64-minute mix four times. Deck B continues its four-second loop with the scrolling renderer active.

Both versions run first once for each browser position and cue schedule. The source reply is immediate. The cue falls due 4 ms after selection or 5 ms after the deck request. The software renderer uses 512-frame buffers and the existing 16.67 ms limit. Network access stays denied for each replay process.

## Results

The first headphone buffer changed later in all four early-cue pairs. Each cell gives the current renderer first and the trial second. Waveform times start at selection. Headphone times start at the cue deadline.

| Browser and cue | First full waveform, two pairs | First headphone buffer, two pairs | Late buffers |
| --- | --- | --- | ---: |
| Partly open, selection | 72.06 to 71.37 ms and 64.58 to 72.62 ms | 34.02 to 41.19 ms and 29.55 to 40.76 ms | 8 to 8 of 8 |
| Closed, selection | 58.64 to 64.63 ms and 46.16 to 69.95 ms | 17.73 to 31.36 ms and 11.23 to 34.06 ms | 7 to 8 of 8 |
| Partly open, deck request | 64.25 to 70.41 ms and 70.37 to 73.10 ms | 15.89 to 23.11 ms and 17.84 to 16.73 ms | 1 to 2 of 8 |
| Closed, deck request | 74.27 to 56.57 ms and 68.59 to 70.16 ms | 24.57 to 22.66 ms and 26.35 to 29.16 ms | 6 to 5 of 8 |

In the first partly open pair, the current renderer accepted the cue at 31.42 ms. The trial accepted it at 31.05 ms. The wait for the next render rose from 2.51 to 10.07 ms. In the reversed pair, native acceptance already took 6.20 ms longer on the trial.

All 64 loads opened the exact mix and displayed 388,443 waveform bins, 168 sections and eight cues. The peer matched 15,868,416 stereo frames with zero read misses, missing frames or I/O errors. Both raster surfaces prepared by the final check in every run.

Seven focused Mac tests passed across eleven cases. The iOS SDK parsed the changed source. Keep the current renderer because the trial delayed the first cue after selection in every pair. The original freeze, physical A10X response and eight-hour set remain open.

The evidence folder `TestBuilds/r1442` holds the trial patch and tests, binary digests, fixture checks, run settings and results.
