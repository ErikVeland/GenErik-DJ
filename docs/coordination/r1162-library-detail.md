# R1162 · Keep the library load slider mounted

## What held the first layout

The [highlighted song replay](r1159-selection-layout.md) used the 64-minute mix, 6,036 saved tracks and the tablet panel policy. The other deck played a four-second loop. The Mac requested a headphone cue 4 ms after selection.

On `f3eacb563`, clearing the selection replaced the whole slider because its SwiftUI identity was the track ID. This also reset an active gesture.

A private comparison isolated the slider and the rest of the detail pane. Each variation ran ten loads in each order. The control ran at the start, middle and end. Each run included two new registrations. The times below are medians.

| Mac variation | Loads | Layout in ms | Cue to SwiftUI in ms |
| --- | ---: | ---: | ---: |
| Control | 30 | 17.60 | 27.55 |
| Keep the slider | 20 | 16.56 | 26.04 |
| Isolate recommendations | 20 | 16.84 | 25.48 |
| Both | 20 | 16.36 | 25.38 |

| Diagnostic control | Loads | Layout in ms | Cue to SwiftUI in ms |
| --- | ---: | ---: | ---: |
| Keep the previous song in the hidden header | 20 | 16.04 | 24.64 |
| Omit the detail header | 20 | 15.67 | 23.59 |

The app keeps the header and still clears the selection. The recommendation list has its own view. The app keeps the slider mounted and ties the gesture to the song selected at touch down.

## Contact checks

The slider cancels a held contact when the song changes. The gesture also checks the original ID as the finger moves and on release. The load action checks the current selection. The controller and the front phone layout keep their existing controls.

All 34 focused tests passed. One test changed the song at release. Another cleared the selection and selected the original song again during the same drag. A fresh contact can still load the next song. The checks include both the iPad knob rule and the standard drag.

## Full views

The [previous run](r1161-pool-write.md) and the regular build each ran 120 selections. They used the same files and window size. Both browser renders matched the earlier renders except for 252 clock pixels at each size.

| Mac measurement, median / worst in ms | R1161 | R1162 |
| --- | ---: | ---: |
| First layout | 17.02 / 22.46 | 16.54 / 20.18 |
| Pending view mount | 13 / 18 | 12 / 15 |
| Scheduled cue to handler | 18.42 / 23.87 | 18.32 / 23.25 |
| Scheduled cue to SwiftUI | 26.01 / 32.00 | 25.72 / 33.29 |

| Mac measurement, median / worst in ms | R1161 | R1162 |
| --- | ---: | ---: |
| Main queue interval through commit | 22.68 / 28.12 | 22.55 / 27.43 |
| Interval ending after commit | 10.02 / 16.90 | 10.12 / 16.48 |
| First transport commit | 71.10 / 73.19 | 73.90 / 76.00 |
| Repeat transport commit | 48.83 / 54.91 | 48.51 / 56.88 |

First layout and pending mount took less time. The worst cue and transport times increased. The longest main queue interval still started at selection on 119 loads.

Every scheduled cue reached SwiftUI before commit. All openings matched. The peer loop stayed intact. The offline renderer reported no missing frames, read misses or I/O errors. It released its stream buffers.

After the hold, verify both displays and physical load gestures on the A10X. Change the selected song with another contact while holding the slider. Check that the previous drag cannot load either song. Verify audio continuity and first playable audio separately.

Private evidence in `TestBuilds/r1162` includes the source revisions and patches for each run. See `isolation.txt`, `regular.log`, `compare.log`, `toolbar.log`, `tabletCueDetailRegular120.log` and `regular120.txt`.
