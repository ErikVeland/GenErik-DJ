# R1392 Defer geometry for an unused section editor

[R1389](r1389-handoff-profile.md) located extra work after pending mount when the browser started partly open. That dismissal resizes both decks. The previous [editor observation trial](r1380-section-editor-observation.md) still wrote dimensions when there was no section-editor session.

This trial skips those writes before they reach SwiftUI state. The inline editor gets the latest height, orientation and handle size when it opens. An existing session still receives geometry updates and validates its track and load identity. The full-height editor uses its existing action.

## Checks

The focused editor check opens at the current size, resizes and restores the view, then replaces the track. It verifies usable bounds, the retained session during resize and the discarded session after a different load. All eleven focused cases passed. The iOS SDK parsed the changed files.

## Private mix replay

The Release Mac replay uses the private 64-minute R1235 mix. Each process walks 448 catalogue steps, makes a first load and repeats it three times. The peer deck plays its four-second loop. The browser starts closed or partly open. Both versions run first once in each pairing.

The cue falls due either 4 ms after selection or 5 ms after the deck request. The replay retains the 512-frame software buffer and 16.67 ms cue limit. It measures the pending mount, the first main-queue callback, the deck-to-transport wait and the full waveform handoff.

Each time below is the worst across both run orders. The control comes first.

| Browser and cue schedule | Pending mount to callback, first | Pending mount to callback, repeat | First full waveform | Late cues |
| --- | ---: | ---: | ---: | ---: |
| Closed, 4 ms after selection | 7.50 → 6.65 ms | 12.83 → 11.68 ms | 75.27 → 70.26 ms | 8/8 → 7/8 |
| Partly open, 4 ms after selection | 17.96 → 15.87 ms | 22.75 → 20.24 ms | 82.89 → 78.00 ms | 8/8 → 8/8 |
| Closed, 5 ms after deck request | 6.84 → 7.73 ms | 12.55 → 12.22 ms | 71.90 → 72.74 ms | 6/8 → 3/8 |
| Partly open, 5 ms after deck request | 18.28 → 15.85 ms | 23.53 → 19.85 ms | 77.91 → 75.92 ms | 2/8 → 3/8 |

With the browser partly open, the worst repeat interval after pending mount shortened by 2.51 and 3.68 ms. The closed deck-request runs recorded three fewer late cues. The partly open deck-request runs added one late repeat. Its cue entered the native queue at 8.20 ms and crossed the headphone threshold at 20.01 ms.

All 64 loads kept the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 15,327,232 stereo frames. The stream recorded zero read misses, missing frames and I/O errors.

## Decision

Keep the deferred editor geometry. It removes writes to the inactive editor and reduced the slowest Mac callbacks after pending mount in both partly open schedules. Cue misses fell from 24 to 21 across 32 loads per build. The partly open deck-request result, the reported freeze and physical A10X response remain open.

`TestBuilds/r1392` holds the source patch, executable and fixture digests, focused checks and replay logs.
