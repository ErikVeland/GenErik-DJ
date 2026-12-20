# R1165 · Moving the decks during library dismissal

## What delayed the callback

The [previous run](r1164-cue-layout.md) placed a delay between the first layout and the main queue callback. The tablet policy retains both decks under the expanded library. At dismissal a vertical offset moves the deck pair and the library together.

The Mac test changed one SwiftUI geometry group at a time. A separate trial used a transform for the offset. Each trial kept the same panels, input gates, waveform views and controls. The groups stayed in place at both stops.

The first series ran the control, seven variants and the control again. The second series reversed the variants and ended with another control. Each run used ten selections and the four-second loop on the playing deck. Each selection requested a headphone cue after 4 ms.

All times in this comparison are medians in milliseconds.

| Geometry groups | Loads | First layout | Render return to timer | Cue to SwiftUI |
| --- | ---: | ---: | ---: | ---: |
| Original | 30 | 16.29 | 5.20 | 24.91 |
| Full stack | 20 | 15.64 | 5.51 | 25.02 |
| Deck pair | 20 | 16.03 | 2.29 | 21.24 |
| Each deck | 20 | 16.10 | 2.33 | 21.85 |
| Separate deck pair and library | 20 | 15.53 | 2.05 | 21.03 |
| Library | 20 | 16.09 | 5.12 | 25.14 |
| Dock | 20 | 16.41 | 4.70 | 24.45 |
| Transform only | 20 | 15.82 | 5.57 | 25.12 |

The counters covered dismissal to the first queued callback. All 170 selections updated the incoming deck body and its geometry once. None updated the playing deck body. The timings point to the way the deck pair moved. They do not identify an internal SwiftUI function or establish the cost on the A10X.

## Regular build

The app groups the deck pair and library separately. The layout dimensions, offset, hit testing and accessibility rules stay the same. The test switches and counters are absent from this build.

All 16 focused checks passed. The new offline test opened the full library and dismissed it during playback. Both deck titles returned within two points of their original rows. The playing deck retained its generation, playback state and source frame. No audio block advanced the offline clock during dismissal. Only the toolbar clock changed in the 1,112 and 834 point comparisons.

The regular comparison used two copies of the 64-minute mix, 6,036 saved tracks and 7,210 Music entries. The library highlighted the selected song before each load. Each run used two new registrations and 118 repeats.

| Median / worst in ms | R1164 | R1165 |
| --- | ---: | ---: |
| First layout | 16.32 / 21.71 | 15.43 / 17.85 |
| Pending view mount | 12 / 16 | 12 / 14 |
| Render return to first timer | 5.29 / 6.88 | 2.25 / 3.08 |
| Source opening returned | 22 / 27 | 18 / 21 |
| Scheduled cue to handler | 17.93 / 23.49 | 13.93 / 17.25 |
| Scheduled cue to SwiftUI | 25.21 / 31.63 | 21.31 / 26.94 |

| Median / worst in ms | R1164 | R1165 |
| --- | ---: | ---: |
| Main queue interval through commit | 22.12 / 27.70 | 18.22 / 25.85 |
| Interval ending after commit | 10.01 / 13.62 | 9.01 / 14.10 |
| First transport commit | 70.20 / 72.32 | 68.46 / 70.50 |
| Repeat transport commit | 48.34 / 54.88 | 44.38 / 50.72 |

The slowest interval after commit increased. The longest interval through commit still started at selection in 116 of 120 loads.

## Saved tracks

Another 120 selections used the saved track ID on each repeat. The worst scheduled cue took 15.64 ms to reach its handler and 25.02 ms to reach SwiftUI. Transport committed within 61.36 ms on first loads and 48.17 ms on repeats. The worst main queue gap reached 26.48 ms. The [earlier saved ID run](r1159-selection-layout.md) peaked at 25.13 ms. That comparison includes the intervening changes.

All 240 cues reached SwiftUI before commit. All file openings matched. The offline loop retained its playback state and generation. The renderer reported zero missing frames, read misses and I/O errors. Both runs released all stream buffers.

The worst main queue interval in each run included registration adoption on the first load. For the highlighted row, the interval started at 32.17 ms and lasted 25.85 ms. The app adopted the new record at 39 ms.

For the second route, the interval started at 17.59 ms and lasted 26.48 ms. Adoption occurred at 24 ms. Isolate the work during this interval. Continue to check the first layout on repeat loads.

After the hold, compare the same expanded and closed library loads on the A10X. Verify both displays, live control response, panel drags and audible continuity. A Mac timer and a SwiftUI callback cannot establish when the display changed.

The private evidence in `TestBuilds/r1165` uses `f105fed57` with `probe.patch` or `first.patch`. See `matrix.log`, `counts.txt`, `first.log`, `compare-images.log`, `compare.log`, `saved.log`, `slowest.txt` and both `Regular120` logs.
