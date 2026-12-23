# R1487 · Separate deck resize from browser state during dismissal

[R1486](r1486-isolate-browser-dismissal.md) found a shorter cue wait when the browser stayed open during track preparation. This replay separates the panel geometry change from the browser's visibility and selection updates.

All three modes use one Mac Release executable based on `8e609f72`. Each run walks 448 catalogue steps, opens the same 208-entry Music playlist and uses the mounted slider from the 346-point browser. It loads the private R1235 mix once and repeats the load three times. The peer plays its four-second loop.

- In the normal mode, selecting the mix closes the browser and expands the decks.
- In the geometry-only mode, selecting the mix closes the panel and expands the decks. The model keeps the browser's visibility state and selected row until the measured load has finished.
- In the deferred mode, both the panel geometry and browser state stay open until the measured load has finished.

The geometry-only mode includes the clip and input gates that follow panel geometry. After measurements, both diagnostic modes complete the close with the same selection and presentation. The replay rejects a different selection or an unexpected change in browser extent.

The peer cue uses its mounted headphone button at the relevant height. It falls due 4 ms after selection. All modes use 512-frame audio blocks and the 16.67 ms cue limit. The 100 ms Music reply hold and immediate reply each run all three modes in forward and reverse order.

## Geometry check

The source geometry in the replay window gives each deck 162 points when the browser is partly open and 335 points when it closes. The playlist content height stays at 346 points. The resize moves the retained browser out of the workspace and disables its input.

## Timing

The table gives the first load and the slowest repeat in milliseconds. Layout and waveform times start at selection. Cue signal timing starts when the cue falls due. The display gap covers selection through transport commit.

| Run | Time to first host layout | Cue signal | Display gap | Full waveform |
| --- | ---: | ---: | ---: | ---: |
| Held A, normal | 29.47 / 28.40 | 45.76 / 47.94 | 40.77 / 41.20 | 123.91 / 114.45 |
| Held A, geometry only | 24.95 / 28.45 | 38.97 / 50.44 | 36.13 / 45.79 | 119.61 / 126.30 |
| Held A, deferred | 10.21 / 15.54 | 16.17 / 31.02 | 19.06 / 30.25 | 119.20 / 128.05 |
| Held B, deferred | 23.00 / 14.56 | 31.59 / 35.29 | 31.15 / 30.33 | 126.81 / 135.54 |
| Held B, geometry only | 28.21 / 26.72 | 47.90 / 47.79 | 46.62 / 41.66 | 122.58 / 114.91 |
| Held B, normal | 25.71 / 29.08 | 43.65 / 50.86 | 41.74 / 44.34 | 118.19 / 116.14 |
| Immediate A, deferred | 19.48 / 16.02 | 29.07 / 32.02 | 27.33 / 35.40 | 69.32 / 50.55 |
| Immediate A, normal | 21.86 / 31.41 | 37.04 / 52.69 | 34.35 / 50.05 | 73.98 / 65.98 |
| Immediate A, geometry only | 17.99 / 18.70 | 36.51 / 38.00 | 33.94 / 37.46 | 70.56 / 48.55 |
| Immediate B, geometry only | 24.96 / 27.65 | 46.24 / 47.85 | 40.42 / 46.34 | 79.77 / 60.76 |
| Immediate B, normal | 25.09 / 32.23 | 35.79 / 55.87 | 39.95 / 52.99 | 75.53 / 65.44 |
| Immediate B, deferred | 16.57 / 16.95 | 32.56 / 38.47 | 25.64 / 30.34 | 64.14 / 45.99 |

Compared with a deferred close, resizing on selection delayed the first cue by 7.44 to 22.80 ms and the slowest repeat by 5.98 to 19.42 ms. This held even with the visibility and selection updates deferred. Comparing geometry only with normal dismissal gave mixed first-load results. The slowest repeat cue improved in three of four comparisons, by 3.07 to 14.69 ms. In the remaining comparison it took 2.50 ms longer.

After the incoming deck reached Ready, completing only the pending browser state and forcing a host layout took 3.48 to 9.36 ms. Completing the whole deferred close and forcing a layout took 15.94 to 28.24 ms. These separate measurements start after cue and load checks.

All 48 timed loads reopened the exact source and restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 12,749,312 stereo frames with zero streaming faults. Every normal and geometry-only cue missed the 16.67 ms limit. One of 16 deferred cues met it.

## Time Profiler

One additional held-reply pair recorded four loads in each diagnostic mode. Between selection and the first host layout, resizing at selection raised the running main-thread sample count from 601 to 820. SwiftUI graph samples rose from 560 to 766. Stacks with deck controls rose from seven to 24, and stacks with raster resize work rose from 13 to 27. These groups overlap. The trace leaves most of the graph work unattributed to a particular view.

All eight profiled loads kept the peer loop exact across another 2,129,408 stereo frames. Both profiles kept software render gaps below 13.31 ms.

## Focused checks

Five Release tests passed for browser ownership, pending waveform and native headphone readback. The iOS SDK parsed the temporary diagnostic source.

## Decision

Keep the production dismissal path. Reduce work that follows the deck height change in the controls and waveform surfaces. The section header also receives the waveform rectangle and reads only its horizontal bounds. That dependency can be narrowed independently of the raster resize. Keep immediate dismissal and both deck controls available in the next trial.

The reported freeze and physical A10X acceptance remain open. `TestBuilds/r1487` holds the diagnostic patch, executable digest, geometry check, profiles and replay logs. The repository check reports the same ten historical archive links as the baseline.
