# R1246 · Compare scheduled layout with forced layout

The [previous Mac profile](r1245-view-body-profile.md) measured 16.41 ms of CPU in a forced layout call. The test made this call immediately after selection. The windowed replay now accepts `TDJ_MIX_REPLAY_LAYOUT=scheduled` or `TDJ_MIX_REPLAY_LAYOUT=forced`. Both modes record the actual hosting view layout calls. Leaving the option unset runs the existing replay.

Both modes used the same binary, browser preparation, four-second peer loop and cue schedule. The scheduled mode left the layout after selection to SwiftUI. The Mac ran both modes first for each browser state. Each process made one first load and seven repeats.

## First loads

Times are in milliseconds. Each cell gives forced and scheduled results in that order.

| Browser and run order | First host layout CPU | Host layout CPU through commit | Longest queue gap |
| --- | ---: | ---: | ---: |
| Closed, forced first | 8.72 / 1.50 | 19.73 / 12.59 | 22.21 / 16.74 |
| Closed, scheduled first | 9.00 / 1.29 | 20.23 / 12.32 | 22.21 / 20.16 |
| Expanded, scheduled first | 11.89 / 1.51 | 22.56 / 12.95 | 18.46 / 18.84 |
| Expanded, forced first | 10.62 / 1.54 | 21.74 / 13.19 | 21.34 / 24.24 |

The worst scheduled gap started 16.23 ms after selection and ended at 40.47 ms. It started near the audio return and ended near the transport request. The main thread used 23.89 ms of CPU. Two recorded host layouts accounted for 5.70 ms of that time.

## Repeat loads and remaining checks

The worst expanded repeat gap fell from 18.23 to 17.25 ms. The worst closed repeat gap rose from 16.16 to 16.81 ms. Headphone cue responses stayed within 16.67 ms in both modes. The worst response was 15.64 ms with forced layout and 14.80 ms with scheduled layout.

All 64 matched loads and four default loads retained the full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The existing timer and cue display checks passed.

The Mac requested the provider in the first millisecond of every matched selection. The [saved A10X reports](r1232-display-stages.md) show a gap before the provider request. The 13-second freeze, audible continuity, physical input and display timing remain open on the iPad.

The source patch, binary digest, matched settings, logs and `comparison.txt` are in `TestBuilds/r1246`.
