# R1410 Skip unchanged layout during a browser drag

The browser height stops at the open and closed limits. Drag samples beyond either limit still changed the observable panel state. The workspace could lay out the same geometry on every sample.

For each movement, the workspace stores the latest drag input. It publishes a layout update when the height changes. Movement away from a limit publishes immediately. The drag owner and release rules use the same panel state.

## Drag and mix measurements

The focused check sends three movements past each limit and then moves back into the workspace. The baseline published all three updates at each limit. The fix published zero. Both limits still allowed the next movement to publish immediately. All 12 focused cases passed, including browser ownership and Music dismissal. The changed Swift source passed the iOS SDK syntax check.

The private R1235 check starts with the browser half open, then holds a handle drag at the closed limit. It sends 12 movements beyond that limit before selection and another 12 while the 64-minute mix loads. The Music reply waits 100 ms. An independent renderer plays the same four-second peer loop.

The baseline published 12 updates in each interval on both passes. Before selection, each set of 12 movements also caused 12 AppKit layout calls. These used 21.99 and 22.86 ms of main-thread CPU across the 12 samples.

The fix published zero updates in each interval. The AppKit host made zero layout calls in both preflight samples. The browser moved back to 326 points when the handle returned from the limit. All four loads reached headphones after about 214 ms from Play and kept the peer loop sample-exact. Each replay used a hosted Mac window and offline audio buffers.

## Regular load comparison

Each Release process walks 448 catalogue steps, then loads the private mix once and repeats the load three times. The browser starts partly open. Music replies immediately and the peer deck plays its four-second loop. The cue falls due 4 ms after selection or 5 ms after the deck request. The replay uses 512-frame software buffers and the existing 16.67 ms limit.

| Cue and build | Slowest first full waveform | Slowest repeat full waveform | Slowest first headphone buffer | Slowest repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: | ---: |
| Deck request, baseline | 79.76 ms | 62.53 ms | 24.98 ms | 19.75 ms | 3/8 |
| Deck request, fix | 75.42 ms | 62.99 ms | 18.84 ms | 17.23 ms | 4/8 |
| Selection, baseline | 75.25 ms | 65.06 ms | 42.36 ms | 44.28 ms | 16/16 |
| Selection, fix | 75.42 ms | 59.95 ms | 43.47 ms | 50.58 ms | 16/16 |

The first callback after selection took 5.29 and 7.39 ms longer in the original pairings. In the two rechecks it came 2.12 ms sooner and 1.11 ms later. The worst first callback across all four pairs fell from 39.04 to 38.23 ms. The worst repeat headphone buffer took 6.30 ms longer in the selection comparison. Both builds missed every early selection cue.

All 48 regular loads matched the source opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 11,527,680 stereo frames with zero read misses, missing frames or I/O errors.

Keep the layout updates tied to height changes during drag. `TestBuilds/r1410` holds the baseline failures, source patches, executable and fixture digests, and replay logs. The repository check reported the same ten historical broken links. Physical A10X touch response, the reported freeze and the early cue deadline remain open.
