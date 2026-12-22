# R1397 Check when the renderer takes a headphone cue

[R1396](r1396-section-header-geometry.md) saw seven new late cues during the deck handoff. Five of their commands reached the native queue sooner. In all 64 loads, the first signal change and the output threshold occurred in the same buffer as the new cue target. The older record cannot show whether the renderer passed over a callback after queue acceptance.

The Mac replay now measures callback start and end with the same clock as native queue acceptance. It checks that the headphone target changes by the first callback that starts at or after acceptance. A callback already in progress can take the command if it reads the queue after publication. The replay keeps its separate signal, threshold and SwiftUI timings.

## Replay

The Mac walks 448 catalogue steps and loads the private R1235 mix once, then repeats the load three times. The four-second peer loop plays throughout. The browser starts closed or partly open. The cue falls due 4 ms after selection or 5 ms after the deck request. The replay keeps 512-frame software buffers and the 16.67 ms limit.

Each condition has two first loads and six repeats. Times in the table are the worst values for each load group.

| Browser and cue schedule | First native / headphone | Repeat native / headphone | Late at native acceptance | Late at headphone output |
| --- | ---: | ---: | ---: | ---: |
| Closed, 4 ms after selection | 23.26 / 24.19 ms | 24.36 / 31.45 ms | 7/8 | 8/8 |
| Partly open, 4 ms after selection | 34.64 / 43.63 ms | 39.28 / 47.57 ms | 7/8 | 8/8 |
| Closed, 5 ms after deck request | 18.15 / 22.88 ms | 11.42 / 23.04 ms | 2/8 | 4/8 |
| Partly open, 5 ms after deck request | 16.46 / 25.28 ms | 8.55 / 17.37 ms | 0/8 | 3/8 |

All 32 commands took effect in the first callback after native queue acceptance. Every target buffer contained the first changed signal and met the test signal threshold. Of the 23 late headphone buffers, 16 commands were already late when they reached the queue. The other seven waited for a callback whose start fell after the limit. The longest wait from acceptance to callback start was 11.62 ms.

The peer loop matched 7,654,912 stereo frames across the 32 loads. Each load retained the exact opening, 388,443 waveform bins, 168 sections and eight cues. The stream recorded zero read misses, missing frames and I/O errors.

## Verification scope

Seven focused Mac cases passed. They cover cue scheduling, load anchors, buffer span and cue readback. A separate run used the default buffer setting and passed all four loads. The peer loop matched another 960,512 stereo frames. The replay check separates main-thread delivery and software callback timing from cue application in the renderer.

The selection and deck-request cue limits, reported freeze and physical A10X acceptance remain open. `TestBuilds/r1397` holds the source patch, executable and fixture digests, replay settings and timing logs.
