# R1390 Compare the shared clip on the two-deck tablet

[R1389](r1389-handoff-profile.md) found extra layer and layout work after the pending view mounted with the browser partly open. Each deck and the divider already has its own rectangular clip. This trial removes their shared clip in the two-deck tablet layout. It keeps the deck sizes, geometry group, browser position and play controls.

## Render checks

The Mac harness used the short layout fixture with deck B playing. The control and the trial matched pixel for pixel with the browser closed, expanded, partly open and dismissed. The eight comparisons covered landscape and portrait. Dismissal restored the closed workspace in both orientations. The peer deck kept its generation and source position throughout each capture sequence.

Nine focused cases passed. They cover browser observation, catalogue request updates, deck loading rings, pending waveform height and a replacement recording. The iOS SDK parsed the changed view.

## Private mix replay

Each Mac process walks 448 catalogue steps, loads the private 64-minute mix, then repeats that load three times. The peer deck plays a four-second loop. The browser starts closed or partly open. Each build runs first once in each pairing. The replay retains the 512-frame software buffer and 16.67 ms cue limit.

The cue falls due either 4 ms after selection or 5 ms after the deck request. The comparison tracks the interval from pending mount to the first main-queue callback, host layout CPU and the full waveform handoff.

The table gives the existing clip followed by the trial. Each time is the worst across both run orders.

| Browser and cue schedule | Pending mount to callback, first | Pending mount to callback, repeat | First full waveform | Late cues |
| --- | ---: | ---: | ---: | ---: |
| Closed, 4 ms after selection | 7.26 → 6.90 ms | 12.47 → 12.95 ms | 66.95 → 69.33 ms | 8/8 → 8/8 |
| Partly open, 4 ms after selection | 18.80 → 18.70 ms | 23.41 → 24.32 ms | 83.40 → 81.80 ms | 8/8 → 8/8 |
| Closed, 5 ms after deck request | 7.46 → 6.54 ms | 13.52 → 12.58 ms | 75.20 → 73.35 ms | 8/8 → 6/8 |
| Partly open, 5 ms after deck request | 16.75 → 18.08 ms | 22.55 → 23.09 ms | 74.70 → 80.08 ms | 2/8 → 3/8 |

With the browser partly open, the worst repeat interval after the pending mount grew in both cue schedules. In the deck-request comparison the slowest first callback took 43.83 ms, up from 39.62 ms. First layout CPU before that callback rose from 4.91 to 5.39 ms. The closed deck-request comparison had two fewer late cues.

All 64 loads kept the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 15,320,576 stereo frames. The stream recorded zero read misses, missing frames and I/O errors.

## Decision

Keep the shared clip. The trial preserved the workspace pixels and increased the worst repeat wait in both partly open comparisons. The work that adds to the partly open dismissal, the reported freeze and the physical A10X response remain open.

The same nine focused cases passed on the restored path.

`TestBuilds/r1390` holds the source patch, executable and fixture digests, rendered workspaces and replay logs. It includes the failed first render comparison command and the successful repeat on the same images.
