# R1453 · Compare direct placement of the tablet deck pair

[R1435](r1435-deck-layout-profile.md) observed both decks resize when a partly open browser closes during a Music load. This trial placed both decks and the divider at the rectangles the workspace calculated. It used those sizes during live two-deck tablet playback.

The Mac captured the closed, expanded, partly open and dismissed browser in landscape and portrait. All eight images matched the current layout pixel for pixel. The peer deck kept its playback state, generation and source frame. Three focused Swift tests passed across six cases. The iOS SDK parsed the changed view.

The offline replay walked 448 catalogue steps before one first load and three repeat loads of the private R1235 mix. The peer deck played its four-second loop. The cue fell due 4 ms after selection. The replay used a 512-frame software buffer and the existing 16.67 ms cue limit.

## Partly open browser

Display times measure the longest interval within selection to transport commit. The first host layout and full waveform times start at selection. Each cell gives the current result followed by the trial result.

| Run order | First display gap | Longest repeat display gap | Time to first host layout | First full waveform |
| --- | ---: | ---: | ---: | ---: |
| Current first | 39.13 → 42.80 ms | 44.61 → 45.81 ms | 27.98 → 30.83 ms | 76.44 → 82.03 ms |
| Trial first | 40.16 → 44.27 ms | 45.58 → 46.38 ms | 28.68 → 32.95 ms | 79.19 → 82.79 ms |

The first host layout used 5.45 → 5.85 ms of main-thread CPU in the first pair and 5.57 → 5.50 ms in reverse order. The extra time accumulated largely before the explicit host layout call.

## Closed browser and verification

The first selection-to-commit display gap grew from 31.41 to 33.07 ms with the current build first. In reverse order it grew from 23.33 to 32.30 ms. The first full waveform took longer in both pairs. Late headphone buffers rose from 6/8 to 8/8 with the browser closed. All 16 with the browser partly open missed the limit.

All 32 loads kept the exact source opening, 388,443 waveform bins, 168 sections and eight cues. The peer matched 7,948,288 stereo frames with zero streaming faults. All eight runs passed the timeline checks. The longest software audio callback interval was 17.49 ms in one closed-browser control run.

Keep the existing layout. The reported freeze and physical A10X response remain open.

`TestBuilds/r1453` holds the source patch, executable digests, workspace captures and replay logs.
