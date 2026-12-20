# R1159 · Clear a song highlight during loading

## Why the browser updated

The [saved selection replay](r1158-saved-selection.md) closed the library before the pending deck appeared. The first layout still delayed a cue on the playing deck. The next run highlighted a song in the expanded library before each load. It used the same Music entry as the load control.

Each row read the selected ID to set its background. The iOS controller callback also read that ID on the whole browser. Clearing the highlight rebuilt all ten visible rows through either path. The library button and the catalog task also made the toolbar row and workspace depend on library visibility.

The row background and the controller callback now observe selection separately. The library button and the catalog task have their own views or modifiers. The library still closes on selection. The task retains its original conditions for a refresh.

## Matched Mac runs

Each run used the same saved library and two copies of the 64-minute mix. The other deck played a four-second loop. The replay requested a headphone cue 4 ms after each selection. Each run included two new registrations and 118 repeats. The private comparison enabled the iPad history policy and counted the controller callback in place of hardware output.

The baseline rebuilt ten rows, the toolbar row and the workspace in the first layout on all 120 loads. The change removed all these updates. Each version reported one callback on selection and one on dismissal for each load. Both versions still updated the detail panel. The two initial registrations caused separate row updates after layout.

| Median / worst in ms | Before | After |
| --- | ---: | ---: |
| First layout | 18.77 / 25.27 | 16.71 / 22.68 |
| Pending view mount | 15 / 21 | 13 / 18 |
| Scheduled cue to handler | 20.11 / 26.24 | 18.06 / 23.96 |
| Scheduled cue to SwiftUI | 26.34 / 33.31 | 24.30 / 30.64 |

| Median / worst in ms | Before | After |
| --- | ---: | ---: |
| Main queue interval through commit | 24.23 / 30.32 | 22.17 / 28.06 |
| Interval ending after commit | 8.91 / 14.62 | 8.87 / 14.10 |
| First transport commit | 67.11 / 67.35 | 69.64 / 70.13 |
| Repeat transport commit | 45.11 / 54.42 | 42.88 / 58.43 |

The longest interval started at selection on 118 of 120 loads in both runs. The slowest transport commits took longer after the change. The smaller views reduced the measured layout work. They did not remove all delays.

## Regular Mac build

All 22 focused checks passed. A new test sampled two row backgrounds before selection, after both selections and after dismissal. It verified the callback order. Both browser renders matched the [earlier renders](r1154-load-layout.md) below the toolbar. The 1,077 changed pixels at each size fell within the clock area.

Use `TDJ_MIX_REPLAY_DETAIL=1` with the local window replay for a highlighted Music row. Use `TDJ_MIX_REPLAY_SAVED_IDS=1` separately for saved IDs. The regular Mac tests kept the tablet panel policy and removed the private counters and history override. Each route used another 120 loads.

| Median / worst in ms | Highlighted row | Saved ID |
| --- | ---: | ---: |
| First layout | 17.38 / 22.64 | 14.54 / 19.83 |
| Pending view mount | 13 / 18 | 11 / 13 |
| Scheduled cue to handler | 19.25 / 24.87 | 15.94 / 21.30 |
| Scheduled cue to SwiftUI | 26.78 / 33.76 | 22.82 / 28.24 |

| Median / worst in ms | Highlighted row | Saved ID |
| --- | ---: | ---: |
| Main queue interval through commit | 23.45 / 29.11 | 19.76 / 25.13 |
| Interval ending after commit | 10.28 / 17.33 | 10.25 / 18.34 |
| First transport commit | 77.48 / 79.72 | 67.69 / 69.43 |
| Repeat transport commit | 49.38 / 59.91 | 45.12 / 52.62 |

All 480 cues reached SwiftUI before commit. Every opening matched. The playing loop stayed intact. The renderer reported no missing frames, read misses or I/O errors. It released its 64 MiB of buffers.

The Mac measures callbacks and view mounts. After the hold, check both displays, physical controls, first playable audio and continuous output on the A10X. The 13.23-second freeze and eight-hour test remain open.

The private evidence in `TestBuilds/r1159` includes the base revision and patches for each run. See `layout.txt`, `scope.txt`, `hi.txt`, `prior120.txt`, `changed120.txt` and `repeats.txt`. See also `regular.log`, `render-check.txt`, `toolbar.txt`, `detail120.txt`, `saved120.txt` and `repeats-regular.txt`.
