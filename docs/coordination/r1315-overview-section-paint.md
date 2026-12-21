# R1315 · Compare grouped overview section paint

The [R1313 first-load profile](r1313-fixed-hotcue-slots.md) sampled clipped contour construction during host layout. The [R1306 worker trial](r1306-overview-worker-window.md) prepared those contours off the main thread. Each section still needed its own clip and three layer fills.

This trial groups disjoint section rectangles by colour in the overview. It draws the same three full contours through each combined clip. The replay compares both paint paths in one Release binary. The colour grouping applies only to the overview when several sections use the same colours.

## Retained mix renders

The test read the actual R1235 waveform and aligned all 168 saved sections to its saved beat grid. All six comparisons used six colour masks. The coloured layers issued 18 fill calls per overview instead of 504. The three fallback fills remained in both paths.

| Render size | Scale | Pixels that changed | Changed pixels more than one pixel from a section boundary |
| --- | ---: | ---: | ---: |
| 996 × 24 points | 1× | 4,243 of 23,904 | 1,114 |
| 996 × 24 points | 2× | 10,437 of 95,616 | 4,275 |
| 996 × 24 points | 3× | 17,879 of 215,136 | 8,746 |
| 366 × 24 points | 1× | 2,496 of 8,784 | 171 |
| 366 × 24 points | 2× | 6,469 of 35,136 | 805 |
| 366 × 24 points | 3× | 10,695 of 79,056 | 1,926 |

At 996 × 24 points and 2×, 529 low-amplitude contour pixels became black more than two pixels from a section boundary. The largest channel change in that region was 42 of 255. Keep the existing renderer to retain waveform detail.

In 12 alternating image render pairs at 996 × 24 points and 2×, median thread CPU went from 1.20 to 1.55 ms. The worst render went from 1.50 to 1.61 ms. This check includes image construction outside the live workspace.

## Matched Release replay

Each fresh Mac process walked 448 catalogue steps, refreshed the catalogue during loading, and made one first load and three repeats. Deck A loaded the 64-minute mix while deck B played a four-second loop. The cue was due 18 ms after transport commit. Run order reversed for immediate replies and for replies held for 100 ms.

| Worst first-load measure | Existing paint | Grouped paint |
| --- | ---: | ---: |
| Immediate cue response | 20.68 ms | 20.06 ms |
| Immediate pre-commit queue gap | 25.60 ms | 27.70 ms |
| Immediate queue gap ending after commit | 21.50 ms | 20.54 ms |
| Held cue response | 18.88 ms | 19.14 ms |
| Held pre-commit queue gap | 26.14 ms | 28.46 ms |
| Held queue gap ending after commit | 20.89 ms | 21.40 ms |

All eight first cues exceeded 16.67 ms. All 24 repeat cues met the limit. The first native submissions reached the command queue within 12.98 ms in both modes. The grouped paint trial increased the worst pre-commit gap in both source conditions.

## Verification scope

Four focused Release timing and load stage tests passed in both the trial and restored builds. All 32 replay loads kept the exact source opening, four-second peer loop, 388,443 waveform bins, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The repository check found the same ten broken links in the historical Traktor notes.

`TestBuilds/r1315` holds the trial patch, captures, geometry, timings and replay logs. The Mac used simulated input and an offscreen window. The reported 13-second freeze and eight-hour physical A10X acceptance remain open.
