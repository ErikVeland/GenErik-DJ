# R1269 · Measure the first headphone signal from the retained mix

The existing private replay follows the load to transport readiness. The new replay queues Play immediately after selecting the 64-minute recording. Deck B keeps its four-second loop. Deck A goes to the headphone bus while the master carries deck B. The control plays the same peer loop through a separate transport with no deck A load.

The Mac checked the opening fingerprint and frame count of both audio files against the saved device trace. It used the saved registration, library and tablet layout. Each browser and source condition used one first load and one repeat load in the same process. The delayed condition held the provider reply for 100 ms and accepted Play before the source resolved.

## Playback result

The replay compared 198,656 stereo master frames during the eight loads and their first output checks. Each frame matched the control. Neither transport reported a streaming read miss, missing output frame or I/O error. Deck B kept its generation, playback and loop state.

| Browser at selection | Source reply | First Play to headphones | Repeat Play to headphones |
| --- | --- | ---: | ---: |
| Closed | Immediate | 118.70 ms | 118.25 ms |
| Expanded | Immediate | 117.58 ms | 117.50 ms |
| Closed | 100 ms hold | 213.54 ms | 214.38 ms |
| Expanded | 100 ms hold | 214.41 ms | 213.54 ms |

The first signal appeared 74.07 to 81.41 ms after transport commit across the eight loads. The measure uses the start of the first 512-frame block that reaches the headphone threshold of 0.0001. The replay also records the sample position within its rendered frames. The source first crosses that threshold at frame 3,962, or 89.84 ms into the file.

The initial run passed the first load and caught the previous deck stop fade during repeat setup. The final replay compared the master during this fade and required eight silent headphone blocks before selection. It recorded the fade in the first block of each repeat setup. The initial failure remains in the evidence.

## Scope

Three existing Mac checks also passed. They cover queued Play, the peer output and cue timing. The new test uses offline audio and an offscreen window. It measures a rendered buffer before physical output. The first load can reuse the operating system file cache.

`TestBuilds/r1269` holds the source and fixture digests, timings and logs. A10X touch, audible output and sustained acceptance remain open. The iPad hold continues.
