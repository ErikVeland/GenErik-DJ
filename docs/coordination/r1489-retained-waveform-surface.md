# R1489 · Keep the scrolling waveform surface through resize

[R1487](r1487-isolate-deck-resize.md) separated the deck height change from the browser state update. The profile included more waveform raster work when the deck resized at selection. This trial keeps the native raster surface mounted when the scrolling waveform switches between its preview and its prepared strips.

The surface clears all strip images when the preview takes over. The existing Canvas draws the preview until the exact-size strips cover the viewport. The trial keeps the same strip cache, touch handling and browser dismissal path.

## Surface and pixel check

A Mac fixture loads a playing deck with a grid and two prepared sections. It captures the closed, expanded and partly open browser in portrait and landscape. It then moves the browser another 27 points to get an uncached waveform height, returns to the partly open height and dismisses the browser.

All 12 trial captures matched build 429 pixel for pixel. The trial kept the same native surface through the uncached height change and the dismissal in both orientations. The control replaced it during those transitions in this fixture. The playing deck kept the same phase, source frame and generation in the held-playhead capture.

Seven focused Mac Release tests passed. The raster layer test checks that an empty presentation clears every strip without animation and restores the same strip images when the presentation returns. The iOS SDK parsed both changed application files.

## Private mix replay

The control executable matches the application and test source of build 429. Each offline process walks 448 catalogue steps and selects the same 64-minute R1235 mix with the mounted slider in the 208-entry playlist. The partly open browser starts at 346 points. The peer deck plays its four-second loop through one first load and three repeats.

The headphone cue falls due 4 ms after selection. The software audio block is 512 frames and the cue limit is 16.67 ms. Two paired comparisons hold the Music reply for 100 ms. Two use an immediate reply. Each mode runs in both orders.

Times are milliseconds. Each cell gives the first load and the slowest repeat. The display gap covers selection through transport commit. Full waveform time starts at selection.

| Run | Headphone cue | Display gap | Full waveform |
| --- | ---: | ---: | ---: |
| Held A, control | 30.95 / 50.59 | 35.08 / 48.95 | 129.94 / 117.46 |
| Held A, trial | 43.87 / 52.27 | 43.22 / 49.97 | 118.45 / 113.65 |
| Held B, trial | 53.20 / 45.96 | 44.32 / 40.33 | 127.02 / 126.43 |
| Held B, control | 52.96 / 45.76 | 45.46 / 37.31 | 118.12 / 112.35 |
| Immediate A, trial | 42.11 / 51.47 | 35.30 / 51.29 | 75.33 / 65.85 |
| Immediate A, control | 57.07 / 50.60 | 49.96 / 45.94 | 86.77 / 65.69 |
| Immediate B, control | 50.80 / 47.86 | 41.22 / 49.28 | 81.77 / 65.58 |
| Immediate B, trial | 50.02 / 56.20 | 42.02 / 49.26 | 84.74 / 63.80 |

The slowest repeat cue took 0.20 to 8.34 ms longer in all four pairs. The slowest repeat display gap grew in three pairs by 1.02 to 5.35 ms. The first cue and first full waveform moved in both directions across the four pairs.

All 32 loads reopened the exact source with all 388,443 waveform bins, 168 sections and eight cues. The peer loop matched all 8,498,176 stereo frames and reported zero streaming faults. All 32 early cues exceeded 16.67 ms.

## Decision

Keep the build 429 waveform surface. Retaining the native view alone did not improve worst-case load response in this comparison. The deck resize cost, reported freeze and physical A10X acceptance remain open.

`TestBuilds/r1489` contains the rejected patch, executable digests, captures and raw replay logs. It also keeps the earlier capture attempt that failed an identity assertion before the fixture added the uncached height change.
