# R1373 Switch the pending waveform when Music opens a replacement

Music can replace a file and keep the same library ID. The deck shows a saved preview while it opens the selected file. [R1368](r1368-native-waveform-ownership.md) protects the saved waveform after registration. This check covers the interval after the replacement opens and before registration finishes.

The baseline kept the old waveform while the test held the library service. The two fixtures have the same sample rate and frame count. One case changed the source revision. The other kept the saved revision and changed the opening fingerprint. In both cases, the pending deck still showed the old recording after it verified the new opening.

After opening, the deck now checks the displayed preview against the same source checks it uses for registration reuse. It cancels any pending read for a mismatched preview and shows the verified opening. A matching saved preview keeps its existing read and waveform. The library still owns registration and preserves the saved preparation.

## Focused Mac checks

The baseline logged four pending-preview assertion failures and one post-load waveform assertion failure. The final regression held registration while the peer deck played. In both replacement cases, the pending waveform matched the replacement's decoded opening while registration waited. Both loads kept the same library ID, manual grid and corrected key after registration.

Nine focused Mac tests passed across 15 cases. They covered saved previews before the source reply, replacement and cancellation, a held library, the playing peer, and waveform source ownership. The iOS SDK parsed the changed application file.

## Private mix replay

The Mac used the same saved 64-minute mix and four-second peer loop for both versions. Each process walked 448 catalogue steps, loaded the mix once and then repeated the load three times. The browser either closed at selection or started closed. Headphone cues fell due 4 or 36 ms after selection. The comparison kept the original 16.67 ms cue limit and repeated each condition in reverse run order.

| Condition | Late cues, baseline | Late cues, verified preview | Worst headphone response, baseline | Worst headphone response, verified preview |
| --- | ---: | ---: | ---: | ---: |
| Browser closed, 4 ms | 8/8 | 6/8 | 31.92 ms | 33.82 ms |
| Browser closed, 36 ms | 3/8 | 4/8 | 34.22 ms | 28.30 ms |
| Dismissal, 4 ms | 8/8 | 8/8 | 31.89 ms | 33.66 ms |
| Dismissal, 36 ms | 2/8 | 1/8 | 25.36 ms | 24.03 ms |

The first headphone buffer for the closed-browser 4 ms cue took 3.12 to 9.17 ms longer in the revised runs. Native submission differed by less than 0.16 ms in those pairs. The revised build rendered one more buffer before native submission in the first pair. In the second pair, the first buffer after the deadline started 2.45 ms later. The cue timing remains open. Keep the source check for waveform correctness.

All 64 loads kept the exact audio opening, 388,443 waveform bins, 168 sections and eight cues. The peer loop matched 15,246,336 stereo frames against the independent render. Peak sampled PCM was 96 MiB on both versions. The stream recorded zero read misses, missing frames and I/O errors.

`TestBuilds/r1373` holds the baseline failures, source patches, binary digests, run settings and replay logs. The reported freeze, physical A10X response and eight-hour acceptance remain open.
