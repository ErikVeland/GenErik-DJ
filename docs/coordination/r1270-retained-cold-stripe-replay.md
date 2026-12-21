# R1270 · Replay cold overview jumps in the retained mix

The private replay loads the 64-minute mix on deck A and sends it to headphones. Deck B plays the four-second peer loop on the master. A separate transport plays the same loop as the reference. Both transports render the same number of frames. [First-output replay](r1269-first-mix-output.md)

After the repeat load, the test sends an overview preview gesture and taps the centre of the detail waveform. It uses the saved grid, Sync and one-bar quantisation. The three targets sit about 16, 53 and 32 minutes into the recording. The test renders while the decoder prepares each target.

The first two taps give the decoder time to prepare before the bar. The third tap starts in the final render block before the bar. This lets the clock cross the bar before the source preparation can submit the jump.

## Playback result

The Mac ran all three jumps with the browser closed and an immediate load reply. It repeated them with the browser expanded and a 100 ms load reply delay. Each jump required source preparation and read at least 1.12 MiB of PCM.

| Source ready | Jumps | Preparation time | Tap to landing |
| --- | ---: | ---: | ---: |
| Before the requested bar | 4 | 20.75 to 33.92 ms | 1,782.34 to 1,899.52 ms |
| After the requested bar | 2 | 18.58 to 19.68 ms | 21.65 to 22.11 ms |

All four queued jumps landed in the render block that crossed the requested bar. Both late jumps kept the selected source bar and landed in the first render block after preparation. The overview resumed following the playhead in all six cases.

All 386,048 compared master frames matched the peer loop control. The headphone cue had zero whole blocks below the signal threshold. Neither transport reported a streaming read miss, missing output frame or I/O error. Three focused stripe checks also passed across 14 cases.

## Scope

The first closed-browser replay reached the destination without sampling a queued state. One revision advanced the test clock onto the bar instead of stopping just before it. The final replay covers both preparation timings and retains the earlier logs.

`TestBuilds/r1270` holds the fixture and binary digests, timings and checks. This replay uses simulated gestures and offline audio in an offscreen Mac window. Physical touch and audible output still need the A10X. The iPad hold continues.
