# R1663 · Prepare playlist groups before song rows

[R1662](r1662-phase-matched-playlist-picker.md) found a repeat Cue regression when the playlist chooser reused the Songs rows. The chooser shows playlist groups and counts until the user selects a playlist. This trial prepares those groups directly.

The chooser reads the local playlist groups and the native playlists that contain downloaded tracks. The catalogue already verifies that native membership. The focused tests compare the chooser's groups, order and selection with the full projection. They also check that a groups-only request cannot supply song rows for search or controller browsing.

One Mac Release executable compares the full projection with the groups-only chooser. The replay verifies the route it uses and the number of projected rows. It opens the large catalogue, walks 448 steps and selects the same 208-entry playlist. Each run loads the authorised 64-minute mix once and repeats it three times. The peer deck plays its four-second loop continuously.

The comparison uses both browser heights and both run orders. Music holds the reply for 100 ms. The replay uses 512-frame blocks and the 16.67 ms Cue limit. Corresponding Load releases start at matched peer loop positions.

## Replay results

The controls prepared 103,277 song rows and opened the chooser in 2,390–2,601 ms. The candidate prepared zero song rows and opened it in 74–92 ms. Corresponding Load releases differed by at most 10.67 ms around the peer loop.

The table gives candidate minus control in milliseconds. Each cell gives the first load and the worst repeat for that metric.

| Browser and run order | First changed Cue buffer | Longest display interval | Full waveform mount | Transport commit |
| --- | ---: | ---: | ---: | ---: |
| Partly open, control first | −0.55 / +0.86 | +5.24 / +7.88 | −6.16 / +4.45 | −12.59 / +3.26 |
| Partly open, chooser first | +7.94 / +1.29 | +5.53 / +8.84 | +3.27 / +10.44 | −2.91 / +10.55 |
| Expanded, control first | +5.57 / +7.93 | +6.50 / +7.19 | +10.11 / −11.92 | +7.94 / −7.28 |
| Expanded, chooser first | +4.25 / +4.92 | −4.19 / +7.75 | −1.48 / +0.90 | +0.23 / −4.16 |

All four comparisons widened the worst repeat display interval and delayed the slowest repeat Cue. The slowest repeat also reached native acceptance 4.03–10.32 ms later. All 32 checked Load replays kept peer audio sample-exact across 13,305,344 stereo frames. All 778 post-fade headphone buffer checks matched. Every first changed Cue buffer missed the limit.

## The second host layout

Two host layouts finished before Cue in every load. The second took 0.86–1.55 ms across the 16 controls and 3.19–8.68 ms across the 16 candidate loads. Main-thread CPU accounted for the duration to within 0.014 ms in every pass.

An expanded-browser Time Profiler pair reproduced the longer second layout. It used the same executable and aligned the running samples to the exact layout markers. The check trims 0.2 ms at each end. A sample can belong to more than one group.

| Work sampled during second layout | Full projection | Groups-only chooser |
| --- | ---: | ---: |
| Running main-thread samples | 36 | 266 |
| SwiftUI view graph update | 36 | 266 |
| SwiftUI stack sizing | 3 | 78 |
| Text sizing or glyph shaping | 0 | 77 |
| Native table calls | 0 | 0 |

The expanded host spent 1.06–1.42 ms in the second layout on the control and 5.36–8.94 ms on the candidate. Three corresponding releases matched the peer's source position exactly. The fourth differed by 10.67 ms. The profile shows extra SwiftUI stack and text sizing. It leaves the owner of the extra sizing unresolved.

The eight profiled loads matched another 3,305,984 stereo frames with zero stream faults. The focused Mac Release build ran 35 tests, and the iOS SDK parsed the changed source.

Archive the chooser after the held-reply check. The measured regression is in the second layout during Load, after the picker has already opened. `TestBuilds/r1663` holds the app and diagnostic patches, executable digest, replay logs and aligned profile data. The reported freeze, physical A10X comparison and eight-hour set remain open.
