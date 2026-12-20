# R1154 · Library updates on the first layout

The [last A10X comparison](r1111-post-sync.md#browser-comparison) implicated the browser transition. On the Mac at `df0f51174`, the largest callback interval began at selection on 118 of 120 loads. The worst interval was 29.27 ms. Its first layout used 23.55 ms of main thread CPU in 23.61 ms of elapsed time. The worst scheduled cue took 34.67 ms to reach SwiftUI.

## Isolate the work

The offscreen window used the [tablet panel policy](r1146-panel-replay.md), the saved catalogue, the 64-minute mix and the playing loop. The [cue probe](r1147-cue-response.md) requested a cue on the playing deck 4 ms after selection. The first comparison omitted one area at a time. All areas remain in the app.

| Area omitted | Loads | Median layout in ms | Median cue response in ms |
| --- | ---: | ---: | ---: |
| None | 42 | 17.66 | 27.37 |
| Closed side panels | 28 | 16.90 | 25.85 |
| Library | 28 | 13.85 | 20.48 |
| Deck header | 28 | 16.39 | 23.84 |
| Waveform overview | 28 | 16.80 | 24.60 |

## Why the song list rebuilt

The workspace recreated browser actions as the panel moved. The search bar also read visibility in the parent view. Each of the next 28 control selections evaluated ten song rows. Changing either dependency alone still evaluated ten rows. With both changes, all 28 loads updated the header without evaluating the rows.

The Mac normally uses different recommendation history. A private test enabled the iPad history logic in the disposable workspace. Its recommendation task reads visibility to stop work when the library closes. This brought back all ten row evaluations. The detail pane now observes that state separately.

| Mac run with iPad history | Loads | Rows evaluated on first layout | Median layout in ms | Worst callback interval to commit in ms | Median cue in ms | Worst cue in ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Original | 32 | 320 | 17.79 | 28.90 | 25.25 | 27.99 |
| Stable browser and separate header | 32 | 320 | 17.59 | 25.31 | 25.02 | 28.01 |
| Separate detail pane as well | 32 | 0 | 15.95 | 26.90 | 23.12 | 29.33 |

Both the header and the detail pane updated on each selection in the last comparison. The change reduced typical work. The slowest cue took longer. The remaining first layout cost needs investigation.

## Repeat with the full app views

The four runs used the same test settings and the same catalogue. Each used two fresh registrations and 118 repeat loads. The two original runs used `df0f51174`. The other runs used the R1154 app changes without the temporary counters. The last run also included the updated control tests.

| Time in ms | Original | R1154 | Original again | R1154 again |
| --- | ---: | ---: | ---: | ---: |
| Median first layout | 17.68 | 15.45 | 17.64 | 15.63 |
| Worst first layout | 23.61 | 19.16 | 23.35 | 21.61 |
| Worst pending mount | 20 | 15 | 19 | 16 |
| Median scheduled cue to SwiftUI | 27.11 | 23.37 | 27.10 | 23.88 |
| Worst scheduled cue to SwiftUI | 34.67 | 28.32 | 34.32 | 29.46 |
| Median main queue interval to commit | 23.09 | 20.70 | 22.93 | 21.27 |
| Worst main queue interval to commit | 29.27 | 29.53 | 29.32 | 26.82 |
| Worst interval ending after commit | 16.43 | 15.45 | 17.30 | 15.39 |
| Worst first transport commit | 72.21 | 78.66 | 70.85 | 71.60 |
| Worst repeat transport commit | 57.86 | 51.39 | 58.43 | 52.39 |

All 480 selections kept the peer loop running. Every scheduled cue reached SwiftUI before commit. The file openings matched. The offline renderer reported zero read misses, missing frames and I/O errors. Each run released its 64 MiB of stream buffers.

The two runs with the change improved median layout, cue response and repeat load time. The worst main queue interval and first transport commit still exceeded the original measurements. Selection began the largest interval on 237 of 240 loads with the change. Check the deck updates during that interval next.

These measurements cover SwiftUI state and offline rendering. After the hold, check when the pending deck appears, touch response during loading, both displays, time to playable audio and actual output on the A10X. The 13.23-second stall and the eight-hour set remain open.

## Control visibility

The first render test expected the word “Actions” twice. Revision `b02866e54` removed that caption. The original and changed views failed the same assertion in both orientations. All pixels below the 60-point toolbar matched at 1112 × 774 and 834 × 1052 points.

The test now checks the slider symbol at the expected position on each deck. It uses the existing shape comparison with the same 0.80 threshold and one point of alignment tolerance. It still checks both track titles and timers. All 15 focused tests passed.

The earlier run is in `TestBuilds/r1151/restored120.txt`. See `TestBuilds/r1154` for the revisions, patches, replay logs, `table.txt`, `check-calls.txt`, `history-calls.txt`, `history-table.txt`, `final120.txt`, `base120.txt`, `verify120.txt`, `normal.log`, `base-test.log`, `pixels-base.log`, `pixels-verified.log` and `verified.log`.
