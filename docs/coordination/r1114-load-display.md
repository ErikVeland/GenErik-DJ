# R1114 · Load display work, 19 December 2026

## Saved A10X evidence

In all four clean build 418 loads, the app published the pending selection within 0.5 ms. The first display callback after mounting took 92.1 to 101.2 ms from selection. The Music request followed that callback. Decoding began 118.8 to 129.9 ms after selection. This places the first gap before audio decoding. The [416 panel comparison and 418 timings](r1111-post-sync.md) remain the device baseline.

## Mac comparison

On 3d38eb56a, two tests failed five observation checks. Loading deck B notified readers of deck A's track, load token and waveform transport. A pending selection also notified its peer. Publishing the same selection notified the destination twice. These tests measure dependency changes. They cannot measure how many frames SwiftUI draws.

The app now observes each deck separately. A waveform update reaches each deck that uses the recording. Warm loads reuse complete waveforms with matching source, configuration and reference. The live iPad panel can close when the pending deck appears. A replacement browser presentation rejects the older dismissal. History writes preserve the iPad's song list when both snapshots share the same track index.

The first parallel tests hit the process limit for streaming memory. The serial tests passed. Two tests also held the mock Music provider during shutdown. The mock now releases later background requests after the intended hold. The focused runs passed 39 tests and two separate provider tests. The warm waveform check removed the temporary cache file before reloading.

## Local replay

The Mac asset reader reproduced the saved opening fingerprint and frame count for Calling Africa. Both local copies of GenErik in the Open Air II had 171,300,286 frames. Both had an opening fingerprint starting with 7253c1da61b8. The device fingerprint started with 0ff6b5db5b1b. The Mac run used distinct file URLs and the offline transport. It cannot establish iPad performance.

One session ran 120 alternating loads on deck A while deck B played a four-second loop. The loop and playback generation stayed unchanged. The peer observation probes did not fire. The stream recorded zero read misses, missing frames and I/O errors. Sampled PCM reservations stayed at 64 MiB. Transport acceptance peaked at 45.4 ms. After shutdown, the session still held 64 MiB after two seconds. A separate run with two controllers reached the 128 MiB limit. R1115 tracks the shutdown defect.

The private evidence is in `TestBuilds/r1114`. See `before.log`, `scoped2.log`, `serial2.log`, `hold3.log`, `ownership-final.log`, `actual1.log` through `actual4.log` and `scoped-final.log`. The test reads `TDJ_MIX_REPLAY_FIXTURE` and repeats each source according to `TDJ_MIX_REPLAY_PASSES`.

## R1116 · Section colours and waveform progress

Four observation checks failed on 17cdd970. Setting deck B's sections or load error notified deck A. Completing either a missing or a short waveform cache on deck B also notified deck A.

Section changes now notify readers of the same recording. The two decks can still share an edit. Waveform progress, cache readiness and failures have separate values for each deck. The controls use the same preparation flag as the deck header.

The extended probe watched these values during 240 alternating loads. No watched value changed on the playing deck. The two initial transport times were 34.3 and 23.1 ms. The 238 repeat loads had a median of 19.4 ms and a maximum of 23.5 ms. The stream counters stayed at zero for read misses, missing frames and I/O errors. The session released all 64 MiB after shutdown.

The first compile failed on access to an observation type. The next focused run passed the four new checks. An older test expected full analysis after Stop. The build 418 source already deferred this work until End Performance. The revised test checks both states and the playback generation. All 62 focused tests then passed. The private logs are in `TestBuilds/r1116`. See `before.log`, `focused1.log` through `focused3.log` and `replay1.log`.

## Remaining acceptance

Wait until Erik returns. Use the 2017 A10X, both Music IDs, the same peer loop, settings and cache state. Compare the closed and expanded browser. Record display gaps, selection to visible feedback, actual touch response, time to playable audio and audio failures separately. Repeat the long run with audible output. A delayed control or visible stall still blocks acceptance.
