# R1393 Compare per-deck waveform observation

The waveform and its time readout use the deck's zoom, grid inspection zoom and stopped overview playhead. Three shared dictionaries could notify a view on the other deck when one deck changed those values.

The trial uses the existing per-deck observable slots for all three values. Each slot retains the associated load identity or transport generation. Setting the same value again leaves its observer quiet.

## Checks

The focused check loads both decks and watches each one while it changes the other. On the baseline, performance zoom, grid inspection zoom and the stopped overview playhead notified the other deck. Repeating the same zoom also sent a notification. The change passed those checks in both directions. All 13 focused cases passed, including file-start position, retained zoom and a pending Music waveform replacement. The iOS SDK parsed the changed source.

## Private mix replay

Each Mac process walks 448 catalogue steps, loads the private R1235 mix once and repeats the load three times. The browser starts closed or partly open. The peer deck plays its four-second loop. Both builds run first once for each comparison. The headphone cue falls due 5 ms after the deck request, with 512-frame software buffers and a 16.67 ms limit.

The second comparison changes the playing deck's waveform zoom after the cue reaches the native queue. It records whether that zoom change notifies the incoming deck's waveform observer.

Each time is the worst across both run orders. The baseline comes first.

| Browser and playing deck action | First full waveform | First headphone cue | Repeat headphone cue | Late cues |
| --- | ---: | ---: | ---: | ---: |
| Closed, cue | 72.27 → 69.71 ms | 34.17 → 31.30 ms | 23.47 → 19.12 ms | 6/8 → 5/8 |
| Partly open, cue | 73.90 → 79.54 ms | 26.97 → 27.07 ms | 19.83 → 16.70 ms | 3/8 → 3/8 |
| Closed, cue and zoom | 73.66 → 75.66 ms | 25.80 → 27.12 ms | 19.76 → 22.88 ms | 5/8 → 8/8 |
| Partly open, cue and zoom | 79.39 → 78.73 ms | 25.80 → 23.05 ms | 17.95 → 19.25 ms | 5/8 → 5/8 |

All 32 zoom actions reached the playing deck before the incoming deck committed. The incoming observer received 16 of 16 notifications on the baseline and zero of 16 in the trial.

All 64 loads retained the exact source, 388,443 waveform bins, 168 sections and eight cues. The playing loop matched 15,323,136 stereo frames. The stream recorded zero read misses, missing frames and I/O errors.

## Decision

Keep the existing waveform observation. With the browser closed, the zoom trial added late headphone cues and delayed the first full waveform in both run orders. All 11 existing focused cases passed on the restored path. The reported freeze and physical A10X response remain open.

`TestBuilds/r1393` holds the trial patch, replay probe, executable and fixture digests, focused checks and replay logs.
