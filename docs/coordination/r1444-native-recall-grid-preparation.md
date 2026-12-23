# R1444 · Defer cold Music grid preparation during deck recall

The cached Music recall check sometimes saw two requests to prepare the same audio source. The deck needed the first request for playback. After the deck became ready, magnetic grid preparation could reopen the source if it had no saved events. This happened in two of three isolated R1443 runs and all five runs of its parent. [R1443 recall results](r1443-catalogue-reconciliation-during-performance.md)

Native Music deck recall can now use the event cache without opening the audio for cold grid preparation. Opening the grid editor allows the worker to prepare missing events. The worker uses the existing source verification, performance checks and matching load identity.

## Verification

The cold recall case removes the event cache before reopening the workspace. The warm case supplies a valid cache. Both wait for the event task before counting source requests. The cold case then opens the editor and checks that the events become ready for the same deck generation.

Six focused Mac tests passed across 12 cases. Both recall cases passed in all five isolated reruns. The cold case made one additional source request after the editor opened. The warm case kept one total source request. The iOS SDK parsed the changed Swift files.

The offline private R1235 recall opened the exact 64-minute mix with one playback source request and zero cold grid requests. Deck A reached Ready with the saved grid, key and all 388,443 waveform bins. The first combined replay failed the requirement that deck A start empty for the browser check. The final runs use separate processes for recall and browser handoff.

The two browser runs loaded the mix four times each with the peer deck looping. All eight loads restored the exact source, 388,443 waveform bins, 168 sections and eight cues. The peer matched 1,984,000 stereo frames with zero read misses, missing frames or I/O errors.

All eight early headphone buffers exceeded the 16.67 ms limit. The worst buffer took 48.16 ms with the browser partly open and 34.16 ms with it closed. The reported freeze, A10X response and eight-hour set remain open. The iPad stayed on hold.

The evidence folder `TestBuilds/r1444` has the source patch, build results, fixture digest check, failed combined replay and final logs.
