# R1438 · Verify saved Music preparation and offline playback

[R1426](r1426-priority-crate-replay.md) reopened saved preparation through the app. This check uses the private R1235 audio to measure the incoming headphone signal and to verify the saved preparation in the same playback session.

The Mac test runner denies networking for the replay process. A loopback connection under that policy returns a permission error. The fixture provider reads local file URLs. The playback test starts from a disposable copy of the saved library, waveform and arrangement files.

## Playback results

Both local decoder paths returned bit-for-bit identical stereo samples through the last frame of both files at 44.1 kHz. The mix contains 171,300,286 frames and the peer contains 17,412,387 frames. The saved mix analysis covers 171,303,025 frames. The check verifies the two clocks independently and tests cue positions against the playable source bounds.

The first and repeat Music loads reached the headphone bus. During both passes the app reopened 388,443 waveform bins, 168 sections and eight actionable cues. The saved grid, key and arrangement matched their disk values. All generation 14 rhythm frames remained available. The saved grid has no accepted rhythm marker. The first check assumed it did and failed. The revised check verifies both the rhythm result and the saved acceptance decision.

Three cold waveform seeks landed on the expected bars. The two loads and three seek intervals matched 236,544 stereo frames on the playing peer deck. The streaming checks found zero read misses, missing frames and I/O errors. Thirteen focused native-load and waveform cases also passed.

The saved-track-ID route opened the exact file in all four loads, including the first load from the saved workspace. Each load reopened 388,443 bins, 168 sections and eight cues. The peer loop matched another 957,440 stereo frames, with zero read misses, missing frames and I/O errors.

## Priority crates

The network-denied storage replay reopened rhythm, full waveforms, arrangements and actionable cues for all 99 saved registrations. It retained all 80 arrangement replies that arrived before rhythm and recovered from 18 simulated reply failures. A second fixture reopened the same components for 138 recordings, including 39 simulated registrations.

The 14 verified [MP3 decode identities](r1238-mp3-boundaries.md) matched seven recordings in the saved library. None matched the 99 saved priority-crate registrations on digest, sample rate, frame count and channel count. The local playback result applies to the verified R1235 mix and peer files. The crate checks exercise preparation and saved cues.

| Crate | Entries | Saved registrations with reopened preparation |
| --- | ---: | ---: |
| H&D 00 Floor Run | 59 | 47 |
| FNAF 00 Floor Run | 68 | 52 |
| FNAF Priority Requests | 25 | 10 |

The crate counts overlap. The replay uses saved replies from disk. Live service coverage, Apple Music provider playback on the iPad and offline audio across the three crates remain open.

`TestBuilds/r1438` holds the network profile, denial proof, binary and fixture digests, settings, complete results and initial failed assertion. The opt-in checks are in `MixReplayTests.swift`.
