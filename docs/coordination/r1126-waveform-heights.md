# R1126 · Waveform height preparation

The saved build 414 main thread trace showed waveform drawing about 180 to 210 ms after both sampled selections. It occurred after the first pending display delay. The fallback waveform now reads the peak, body and core values together. It leaves empty columns at zero. The section boundaries, colours and path geometry stay the same.

## Mac comparison

The optimised Swift harness compared the previous code from `ad7fd14f7` with the new function. It alternated the order for eight pairs of 120 iterations at each width. All 45 paths matched across three widths, five positions and three layers. The table shows median times to prepare the heights and paths. It excludes layout, filling and presentation.

| Columns | Previous, µs | R1126, µs |
| --- | ---: | ---: |
| 512 | 23.40 | 15.93 |
| 2,048 | 104.47 | 74.85 |
| 2,732 | 141.70 | 100.08 |

The first render test missed the Intro label in all 24 images. With only the height change reverted, the same check failed on all 24 images. Each pair of PNG files matched byte for byte. The fixture had assigned the track and arrangement directly without publishing a playback snapshot. It now calls the normal playback refresh and checks the header value before drawing. The original text and colour checks remain in place.

All 21 tests passed after the fixture change. The 24 renders covered both decks, normal mode, effects and freeze, two positions and both waveform sources. See `TestBuilds/r1126/comparison.log`, `render-comparison.log`, `refreshed.log` and `render-refreshed`. The initial harness compile and test failures remain in the same folder. After the hold, repeat the A10X load with the browser open and the other deck playing.
