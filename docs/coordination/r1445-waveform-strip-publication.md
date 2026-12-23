# R1445 · Publish scrolling waveform strips in groups

The scrolling waveform updated its SwiftUI cache once per rendered strip. With a cold viewport and a distant loop start, one request could write the cache nine times. The renderer needs all three visible strips before it can replace the preview.

The trial prepares the visible strips first and publishes their cache together. It publishes the outer strips and loop-start strips as a second group. A request with all its strips cached skips source preparation. Each request keeps the same tile order, dimensions and drawing code.

The focused check verifies that the three visible strips precede all offscreen strips in a loop window. The other waveform checks cover rendered pixels, strip spacing, loop jumps and the preview.

## Private mix replay

The Mac compares `4244cae3` with the trial. Each process loads the private 64-minute mix four times while the peer plays its four-second loop. It uses the tablet layout, scrolling renderer and a software frame clock at 120 Hz. Network access stays denied.

The source reply is immediate. The cue falls due 4 ms after selection or 5 ms after the deck request. Each browser position and cue schedule runs in both version orders. The 512-frame buffer and 16.67 ms cue limit apply.

## Results

The table gives the current renderer first and the trial second. Waveform time starts at selection. Headphone time starts at the cue deadline. The first load in each process has no loaded track on the incoming deck. The operating system can retain audio and metadata across processes.

| Browser and cue | First full waveform, two pairs | First changed headphone buffer, two pairs | Late buffers |
| --- | --- | --- | ---: |
| Partly open, selection | 74.97 to 66.53 ms and 73.81 to 76.23 ms | 42.37 to 30.24 ms and 37.28 to 35.66 ms | 8 to 8 of 8 |
| Closed, selection | 68.92 to 70.33 ms and 74.90 to 72.43 ms | 28.84 to 24.07 ms and 28.93 to 33.04 ms | 8 to 8 of 8 |
| Partly open, deck request | 72.05 to 75.10 ms and 68.25 to 73.91 ms | 18.61 to 15.88 ms and 22.54 to 24.10 ms | 2 to 1 of 8 |
| Closed, deck request | 72.19 to 71.47 ms and 73.81 to 58.31 ms | 22.36 to 32.88 ms and 20.71 to 20.47 ms | 4 to 4 of 8 |

In the first closed deck-request pair, native cue acceptance took 21.16 ms on the current renderer and 23.47 ms on the trial. The time from acceptance to the changed buffer rose from 1.20 to 9.41 ms. The longest peer display interval rose from 66.16 to 90.08 ms across the full workload. The longest software audio callback interval rose from 13.44 to 18.11 ms.

All 64 loads kept the exact mix opening and restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 15,863,296 stereo frames with zero read misses, missing frames or I/O errors. Both raster surfaces prepared in every run. The thread logs place file opening and decoding on workers. They place pending mount, waveform mount and transport commit on the main thread.

Seven focused Mac tests passed. The iOS SDK parsed the changed Swift files. Keep the current renderer because of the longer peer display interval and the later closed-browser cue. The reported freeze, physical A10X response and eight-hour set remain open.

The evidence folder `TestBuilds/r1445` has the trial patch, executable digests, fixture check, replay settings, raw logs and results.
