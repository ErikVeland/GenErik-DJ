# R1409 Keep a browser drag under its first control

The browser header and resize handle both used the same drag state. The handle could treat a second touch as its own drag even when the header already held the pane. It could move the pane, close it or cancel the header's pull. A late header callback could also change a handle drag after the viewport reset.

The workspace now records which control started the drag. Only that control can move, finish or cancel it. Ending a drag or resetting the pane clears ownership. A handle that receives a rejection waits for the finger to lift before it can start a new drag.

## Offline touch checks

The tests reject a second move, release and cancellation during a header pull. They also reject a late header cancellation after a viewport change and a new handle drag. Both tests reproduced the conflict with the legacy callbacks. With the fix, the rejected handle events produced no browser geometry notification.

The private R1235 check starts a header pull from the half-open browser and holds the Music provider reply for 100 ms. It sends a competing handle movement and release after selecting the 64-minute mix. The legacy callbacks accepted the handle and closed the browser in both passes. The header's next movement had no effect.

With the fix, the browser held at 318 points through both loads. The next header movement brought it to 304 points. All four loads reached headphones and kept the peer loop sample-exact. These Mac checks send the callbacks that the two controls use.

All 14 focused cases passed, including the delayed Music resize and normal dismissal checks. The changed Swift files passed the iOS SDK syntax check.

## Regular load comparison

Each process walks 448 catalogue steps before the first mix load. The first load and three repeat loads start with the browser half open and Music replies without a test delay. The peer deck plays a four-second loop. The replay uses 512-frame software buffers and the 16.67 ms response limit.

| Cue and build | Slowest first full waveform | Slowest repeat full waveform | Slowest first headphone buffer | Slowest repeat headphone buffer | Late buffers |
| --- | ---: | ---: | ---: | ---: | ---: |
| Deck request, baseline | 75.26 ms | 59.55 ms | 22.02 ms | 13.72 ms | 2/8 |
| Deck request, fix | 72.79 ms | 61.10 ms | 26.67 ms | 17.56 ms | 3/8 |
| Selection, baseline | 80.25 ms | 63.80 ms | 41.73 ms | 50.62 ms | 8/8 |
| Selection, fix | 79.83 ms | 61.81 ms | 37.21 ms | 50.47 ms | 8/8 |

The cue falls due 5 ms after the deck request or 4 ms after selection. With the fix, the native queue accepted the additional late repeat cue at 9.13 ms. The renderer took it in the next software callback, which started at 17.49 ms.

All 32 ordinary loads matched the source opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 7,682,048 stereo frames with zero read misses, missing frames or I/O errors.

Keep browser drag ownership. `TestBuilds/r1409` holds the legacy failures, source patches, executable and fixture digests, and paired replay logs. The repository check reported the same ten historical broken links. Physical multi-touch, the reported freeze and the early cue deadline remain open.
