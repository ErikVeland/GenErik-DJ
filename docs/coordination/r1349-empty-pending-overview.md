# R1349 Check an empty pending overview

The first five measured loads built a pending overview Canvas without waveform bins or progress shading. The empty draw took only a few microseconds. This trial checks the cost of creating and updating its view and layer. [First waveform draws](r1348-waveform-canvas-handoff.md)

## Trial

Use a clear overview while the pending preview has no bins or recorded progress. Keep the overview Canvas when the preview has bins or shows progress. The loaded waveform keeps its current Canvas and controls.

One Mac Release executable runs both paths. Each process walks 448 catalogue steps and makes one first load and three repeats. The expanded browser uses a highlighted song. With the browser closed, the replay uses a direct Music command. The Music reply is immediate or held for 100 ms.

The four-second peer loop plays throughout. The headphone cue is due 4 ms after selection. The probe measures the first pending draw and the time from decoder readiness to main-actor receipt.

## Results

The trial skipped the empty overview in all six first loads. The control drew it once per first load. Both paths drew populated previews, and the test renders matched pixel for pixel on both decks. The renders covered the empty overview, the progress shading and populated waveform bins.

The first queue callback arrived 2.01 to 2.71 ms sooner in all three expanded-browser pairs. The closed-browser pairs varied. The table gives the worst first and repeat values for each route.

| Route and measure | Control first | Trial first | Control repeat | Trial repeat |
| --- | ---: | ---: | ---: | ---: |
| Expanded, first callback | 27.01 ms | 24.64 ms | 31.14 ms | 27.75 ms |
| Expanded, first changed headphone buffer | 31.00 ms | 27.31 ms | 33.14 ms | 32.01 ms |
| Closed, first callback | 27.25 ms | 27.89 ms | 26.94 ms | 27.22 ms |
| Closed, longest queue interval | 31.92 ms | 36.56 ms | 28.61 ms | 27.20 ms |

In the held closed-browser pair, the first changed headphone buffer rose from 16.87 to 29.42 ms. The first non-empty pending detail also arrived 4.05 ms later in that pair. It arrived 7.73 ms later in the first closed-browser pair with an immediate reply. The reverse-order immediate pair improved by 0.91 ms.

All 48 loads exceeded the 16.67 ms headphone deadline. All kept the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 11,896,832 peer frames. The stream reported zero read misses, missing frames and I/O errors.

Set aside the trial. The expanded-browser first pending draw advanced by at most 0.75 ms. Three focused Mac tests passed across seven cases. The iOS SDK syntax check passed. The original freeze, physical control and display response, and eight-hour A10X acceptance remain open.

`TestBuilds/r1349` holds the trial patches, executable and fixture digests, raw logs and comparison. The repository check reported the same ten historical broken links.
