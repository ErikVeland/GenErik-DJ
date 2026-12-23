# R1443 · Defer Music catalogue cleanup during playback

A Music catalogue refresh used to reconcile the saved library before it made the catalogue available. Removing unavailable recordings can encode and rewrite the full workspace. New Music registration uses the same serial library worker. The saved build 409 trace recorded a long wait before the deck load request. [Saved device report](r1261-retained-load-contention.md)

The refresh now publishes the current catalogue during a protected performance and defers workspace cleanup. The DJ can browse fresh results and load available Music sources. Ending the performance requests a fresh catalogue before cleanup. Unavailable recordings still go into the local recovery archive.

An idle reconciliation checks for performance before it enters the scan, between records and before the full save. If performance starts during that work, the refresh can still publish the catalogue and defer cleanup. An atomic file write in progress can finish before the library worker takes the next request.

## Verification

The focused workflow changes the catalogue while deck B plays. It checks that the new track loads, the playing deck keeps its generation and the saved preparation remains available. It then ends the performance. The test checks that the app archives the unavailable recording and keeps the new registration.

The new workflow test failed on `edbf6a54` because the refresh removed the unavailable recording during playback. The protected refresh and four related cases passed on the trial. A separate cached deck recall test sometimes prepared the same source twice. The same duplicate preparation occurred on `edbf6a54` in all five isolated reruns. The iOS SDK parsed the changed source.

The archived [active-scene control](r1441-scrolling-waveform-replay.md) reproduced the reduction from 6,037 recordings to 5,974 during playback. The private trial retained all 6,037 recordings during refresh with the browser partly open and closed. The refresh calls took 7.57 ms and 11.54 ms in those two runs. Both runs archived exactly the 63 unavailable recordings after End Performance and retained the mix registration.

All eight trial loads displayed 388,443 waveform bins, 168 sections and eight cues. The peer matched 1,991,168 stereo frames with zero read misses, missing frames or I/O errors. All eight early headphone cues still exceeded 16.67 ms. The reported freeze, physical A10X response and eight-hour set remain open.

The evidence folder `TestBuilds/r1443` holds the source and test changes, verified fixture digests, build results and private replay logs.
