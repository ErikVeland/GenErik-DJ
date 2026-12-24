# R1627 · Compare native and SwiftUI rows on the same playlist load

The earlier SwiftUI playlist replay stopped before it selected the target row. The replay expected the document height to match every row. SwiftUI's lazy list estimates that height before it mounts the rows. The [R1624 Songs comparison](r1624-browser-layout-owners.md#check-the-role-of-the-list) used a different selection route.

The replay now restores the same playlist occurrence at the top of each renderer's list. It clicks the mounted row and checks the exact occurrence ID before it uses the mounted Load slider. The estimated height locates the SwiftUI viewport. The selected ID verifies the click.

The Mac comparison uses the authorised 64-minute R1235 mix and a four-second loop on the playing deck. The replay walks 448 catalogue steps, opens the same 208-entry playlist and selects row 98. Each run measures the first load and three repeats. Music holds its reply for 100 ms. The replay schedules Cue with a 4 ms delay just before Load release. The audio block is 512 frames. The run order reverses between the expanded and partly open browser.

## Results

Every native playlist load ran two host layouts before Cue. Every SwiftUI playlist load ran one. Each timing cell gives the first load and the slowest repeat in milliseconds.

| Browser and list | Load to first layout | First changed Cue buffer | Longest display gap | Full waveform | Transport commit |
| --- | ---: | ---: | ---: | ---: | ---: |
| Expanded, native | 9.67 / 17.77 | 23.12 / 37.84 | 27.64 / 33.02 | 121.98 / 113.58 | 137.02 / 131.88 |
| Expanded, SwiftUI | 15.07 / 23.67 | 26.87 / 42.77 | 21.28 / 39.69 | 124.92 / 127.07 | 149.22 / 144.83 |
| Partly open, native | 27.34 / 23.03 | 40.68 / 41.55 | 47.20 / 38.59 | 119.55 / 126.11 | 134.41 / 139.39 |
| Partly open, SwiftUI | 21.80 / 23.94 | 33.14 / 39.44 | 31.89 / 41.63 | 122.62 / 119.10 | 135.66 / 143.41 |

The expanded SwiftUI list reached its first layout later in all four loads. In the partly open case it improved the first Cue and the slowest repeat Cue, and the longest repeat display gap grew by 3.04 ms. All 16 changes to the headphone signal missed the 16.67 ms limit. Keep the current list and measure the work before the first layout as well as the extra native layout. This comparison covers one pair at each height.

One expanded SwiftUI repeat changed the headphone signal at 42.77 ms. The signal and the independent peer reference crossed the audible threshold together at 128.30 ms. Keep both measurements.

## Verification

All 16 mounted loads selected the expected playlist occurrence and restored 388,443 waveform bins, 168 sections and eight cues. The peer matched all 4,256,256 stereo frames with zero stream faults. All 403 checked headphone buffers matched after the fade. The focused replay scheduling test passed.

The Mac comparison measures AppKit and SwiftUI. The iPad uses UIKit for native rows. Physical A10X response, the reported freeze and the eight-hour set remain open. `TestBuilds/r1627` holds the replay patch, settings, binary digest, logs and summary.
