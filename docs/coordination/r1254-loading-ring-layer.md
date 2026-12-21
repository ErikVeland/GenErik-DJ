# R1254 · Rotate the dock loading ring on its layer

A static ring cut most of the later layout work in the Mac replay. The app now uses one Core Animation rotation for the drawn arc. The ring turns once per second and stays at its starting angle with Reduce Motion. The Play button continues to own input. See the [static ring comparison](r1253-loading-ring-replay.md).

The layer keeps its animation across view updates. It removes the animation when Reduce Motion takes effect or the ring leaves the dock. The arc keeps the same colour, stroke and round caps. See the [Core Animation repeat setting](https://developer.apple.com/documentation/quartzcore/camediatiming/repeatcount).

The three dock snapshots matched the original pixels with zero, one and two decks loading. The focused tests checked the clockwise rotation, its removal for Reduce Motion and queued Play during registration.

## First trial

The first implementation created the layer when loading began. With a held reply, median repeat layout CPU after the first callback fell from 57.37 to 1.71 ms. Before the first callback, median layout CPU rose from 3.99 to 4.82 ms. Held repeats with a gap over 16.67 ms before the reply rose from 16 to 23 of 28.

With immediate replies, the median paired time to the first callback rose in three of four repeat comparisons. The revised dock mounts the layer before selection. Preparing a track shows the ring and starts rotation. Finishing the load hides the ring and stops rotation.

## Mounted layer

The dock test tracked the same two layers from idle through load and back to idle. It checked the rotation state on each deck. All three dock snapshots still matched the original pixels.

| Held source, repeats | Original ring | Mounted layer |
| --- | ---: | ---: |
| Median layout calls after the first callback | 569 | 3 |
| Median layout CPU after the first callback | 57.17 ms | 1.93 ms |
| Queue gaps over 16.67 ms before the source reply | 17 of 28 | 9 of 28 |
| Worst queue gap before the source reply | 20.54 ms | 20.29 ms |

The worst full gap on a first held load rose from 21.93 to 25.38 ms. The revised gap began at 104.34 ms, after the provider reply at 101.08 ms. It ended near the transport request. The first callback on that load ran at about 12 ms.

| Immediate source | Original ring | Mounted layer |
| --- | ---: | ---: |
| Repeat gaps over 16.67 ms through writes | 7 of 28 | 2 of 28 |
| Worst repeat gap through writes | 18.63 ms | 17.37 ms |
| Worst first-load gap through writes | 24.14 ms | 25.68 ms |
| Worst simulated cue response across loads | 21.17 ms | 15.64 ms |

The worst repeat gap with an immediate reply fell in all four comparisons. The largest revised first-load gap began at 9.85 ms with the browser closed. The opening had returned. The gap ended around the transport request at 35 ms. The simulated cue responded in 8.18 ms on that load. Keep the mounted layer and trace the later first-load gap separately.

Three focused Mac tests and 128 retained mix loads passed with the mounted layer comparison. The runs used both browser states and run orders. They kept the peer loop, full waveform, 168 sections and eight cues. The offline renderer reported zero read misses, missing frames and I/O errors. The Mac tests cover simulated input and offscreen rendering. The reported 13-second freeze, physical A10X response and eight-hour acceptance remain open.

`TestBuilds/r1254` holds the first trial. Its `retained` directory holds the mounted-layer patch, binary digests, renders and paired timings.
