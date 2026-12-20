# R1168 · Cue response during a mix load

The [registration comparison](r1167-registration-layout.md) scheduled every headphone cue 4 ms after the selection. That usually placed the input inside the first layout. It left the rest of the load unsampled.

The Mac replay now accepts `TDJ_MIX_REPLAY_CUE=phases`. Successive passes schedule a single cue at 4, 12, 20 and 28 ms. Both copies of the mix get the same delay on each pass. The original `TDJ_MIX_REPLAY_CUE=1` keeps the fixed 4 ms delay. The test change leaves the app unchanged.

The replay uses the same two copies of a 64-minute mix, the saved library and the tablet panel layout. The other deck plays a four-second loop. The timer runs on the main queue. A SwiftUI observer reads the headphone button state. These measurements exclude physical input and display presentation.

## Fixed timing

Five focused checks passed. A control run used 120 highlighted selections at the original delay. The slowest cue took 28.24 ms to reach SwiftUI. It fell due 3.95 ms after selection. Its handler ran at 23.96 ms and SwiftUI observed the change at 32.19 ms. Transport committed at 49.76 ms.

## Changing the timing

Each route has 30 samples at each delay. The two first registrations fall in the 4 ms group. All later delays use repeat selections.

| Scheduled delay | Highlighted row to handler | Highlighted row to SwiftUI | Saved ID to handler | Saved ID to SwiftUI |
| --- | ---: | ---: | ---: | ---: |
| 4 ms | 14.71 / 17.84 | 22.57 / 27.52 | 12.29 / 16.30 | 19.12 / 26.30 |
| 12 ms | 6.83 / 12.57 | 14.97 / 19.50 | 4.60 / 13.13 | 11.30 / 14.04 |
| 20 ms | 8.65 / 16.28 | 11.55 / 17.48 | 9.06 / 11.80 | 10.43 / 13.30 |
| 28 ms | 4.90 / 8.84 | 6.47 / 10.03 | 2.60 / 8.31 | 5.22 / 9.48 |

The pairs give the median and worst time in ms from the scheduled input. The timer starts just before selection. The logs retain the actual difference for each load.

The largest cue delays occurred at the start of the load on both routes. A second wait affected the handler around the handoff. On highlighted load 68, the cue fell due at 19.96 ms. The source opening returned at 19 ms. The handler ran at 36.24 ms, near the transport request at 36 ms. SwiftUI observed the cue at 37.44 ms.

All 360 cues reached SwiftUI before commit. The worst main queue interval through commit was 24.61 ms. All openings matched. The other deck kept its generation, playing state and loop. The renderer reported zero missing frames, read misses or I/O errors. All three runs released their stream buffers.

Check the first layout and the pending waveform handoff separately. After the hold, verify physical touch response and both displays on the A10X. The Mac results cannot confirm audible continuity, the historical 13-second stall or an eight-hour performance.

The private evidence in `TestBuilds/r1168` uses `e5049dc45` with `focused.patch`. See `focused.log`, the three `tabletCue` logs, `control.txt`, `highlight.txt` and `saved.txt`.
