# R1416 Compare pending waveform redraws at the Music handoff

The detail waveform can remain visible after the Music header clears. This comparison checks whether explicit view equality skips work while the drawing inputs stay the same.

The Mac replay uses the private R1235 mix and a partly open browser. It delays the Music reply by 200 ms so the pending detail can appear. It then holds transport while the header changes. The probe counts detail view body evaluations on both sides of that change. The waveform bins, timing, sections, zoom and playhead match across the header change.

Both modes used one Release executable. Each mode ran three times with a mix load and one repeat. On all 12 loads, the detail view evaluated once before the header changed and zero times after it changed. All 12 loads reached headphones. The peer loop matched 110,592 stereo frames during the hold and another 254,464 frames in the headphone check.

Four focused Mac cases passed. One control process passed its Swift test, then the wrapper ran out of space while it saved the exit marker. The reverse-order repeat saved both exit markers. Keep the current detail drawing.

## Layout timing on current main

The ordinary replay at `73424357` uses immediate Music replies and a partly open browser. The table covers seven first loads in fresh Mac processes and 21 repeats. The saved trace records the Music reply in less than 0.47 ms on every load in this group.

| Interval | First loads | Repeat loads |
| --- | ---: | ---: |
| Selection to pending mount | 19.44 to 24.00 ms | 18.29 to 23.36 ms |
| Pending mount to first callback | 9.94 to 15.49 ms | 13.89 to 20.51 ms |
| Host layout inside the preceding wait | 3.55 to 5.54 ms | 4.52 to 6.70 ms |
| Deck request to transport request | 19.23 to 21.89 ms | 9.43 to 13.77 ms |

The callback wait after the pending mount extends beyond the measured host layout call. The earlier [phase profile](r1395-host-layout-boundaries.md) found SwiftUI graph work before that call and layer commits after it. The next comparison should isolate the browser and deck layers in that interval.

The reported freeze, physical touch response and eight-hour A10X set remain open. `TestBuilds/r1416` holds the probe source, fixture and executable digests, test logs and phase summary. The repository check found the same ten historical broken links.
