# R1598 · Save a new Music recording through the playback journal

A Music entry registered from an export can still point to that recording after Music supplies a replacement. When the app needs to register the replacement, it also removes the Music link from the old recording. This path saved the full library.

The playback journal already saves both changes together when the replacement has a registration. The first load of a replacement now uses the same journal. A full journal or an older library still uses the background full save. The source check verifies the full export before the app adopts it.

## Private Mac replay

Each run starts from a copy of the library with an older export registration. The authorised R1235 replacement has 171,300,286 frames and no matching registration. The other deck plays a four-second loop. Ready time starts when the Music provider releases the export.

| Run order | Control to Ready | Journal to Ready | Control save | Journal save |
| --- | ---: | ---: | ---: | ---: |
| Control first | 5.59 s | 3.36 s | 2,130 ms | 36 ms |
| Journal first | 5.24 s | 3.42 s | 1,920 ms | 39 ms |

The replacement reached Ready 1.82 to 2.23 seconds sooner. The control wrote 34.8 MB each time. The revised build wrote 12.9 KB.

All four loads verified the full export once, decoded the waveform once and reused the source check for playback. After reopening, the new recording had all 388,437 bins and owned the Music link. The old recording kept all 388,443 bins and its other Music link. It also kept its saved grid, key and cue loop. The app reopened the new load event. The looping deck matched 1,074,688 stereo frames across the four runs.

## Verification

Five focused Mac Release tests passed across 17 cases. These cover the new registration, an existing exact match, a full journal and source verification. The iOS SDK parsed the changed source.

The initial baseline probe failed its preparation comparison. The recheck used the persisted pre-load record and checked the old recording's cue loop. It passed before the timed pairs.

Eight mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues per load. The playing deck matched 2,148,864 stereo frames with zero stream faults. Early headphone cue responses took 31.65 to 51.93 ms. All eight exceeded 16.67 ms.

The repository check found the same ten broken historical links. `TestBuilds/r1598` holds the tested patch, executable digests and network-denied replay logs. The reported freeze, physical A10X response and eight-hour set remain open.
