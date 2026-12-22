# R1330 Capture song row settings in the browser pane

The [selection profile](r1329-selection-clocked-cue.md) sampled the browser reading its section state inside a song row before the cue handler ran. Each lazy row read the projection and shared browser settings before SwiftUI compared the row with its previous value.

The trial captures the displayed entries, projection version and shared settings in the song pane. Each row checks its own playlist membership and load availability against that snapshot. The existing row identities, playlist scroll history and load actions follow the same paths.

The Release comparison uses the private R1235 mix, the four-second peer loop and 448 catalogue scroll steps. It requests the peer cue 4 ms after selection. Each fresh process makes a first load and three repeats. The pairs reverse run order for both immediate source replies and replies held for 100 ms.

## Catalogue refresh during dismissal

Both versions refresh the saved catalogue as the browser closes. The cue intervals start at the requested cue time. The mount and callback intervals start at selection.

| Worst first-load interval | Held source, control to trial | Immediate source, control to trial |
| --- | ---: | ---: |
| Pending deck mount | 16.55 to 15.18 ms | 16.44 to 15.92 ms |
| First main-queue callback | 27.03 to 25.27 ms | 26.96 to 26.43 ms |
| Native cue submission | 22.83 to 21.08 ms | 22.80 to 22.28 ms |
| First changed headphone buffer | 32.11 to 24.10 ms | 32.62 to 31.11 ms |
| SwiftUI cue report | 38.93 to 29.03 ms | 47.85 to 57.61 ms |

The first changed headphone buffer arrived sooner in all four pairs. All four trial first buffers exceeded 16.67 ms. The worst held-source repeat buffer took 54.54 ms in the trial and 40.57 ms in the control. The worst immediate-source repeat buffer took 32.96 ms in the trial and 53.12 ms in the control.

## Ordinary dismissal

| Headphone cue interval | Held source, control to trial | Immediate source, control to trial |
| --- | ---: | ---: |
| Worst first changed buffer | 22.43 to 17.67 ms | 17.68 to 22.62 ms |
| First changed buffers over 16.67 ms | 2/2 to 1/2 | 1/2 to 1/2 |
| Repeat changed buffers over 16.67 ms | 5/6 to 5/6 | 3/6 to 5/6 |

All eight first native submissions met 16.67 ms. The trial improved both held-source first buffers. The immediate-source first buffer took 4.94 ms longer in the first pair and 1.10 ms less after the order reversed. The extra late repeat buffers in ordinary use ruled out this trial.

## Verification scope

Four focused replay tests and nine browser behaviour tests passed in Release. The first trial build failed because the captured projection name hid the optional browser state in a scroll callback. The tested build uses a separate name.

All 64 loads preserved the exact mix opening, 388,443 waveform bins, 168 sections and eight cues. The stereo master matched 16,578,560 frames from independent playback of the peer loop. The longest scheduled render interval was 13.75 ms. The stream counters recorded zero read misses, missing frames and I/O errors.

`TestBuilds/r1330` holds the matched run logs, trial patch, binary digests and fixture digests. The Mac replay checks software buffers and SwiftUI reports. The original freeze, physical A10X timing and the eight-hour set remain open.
