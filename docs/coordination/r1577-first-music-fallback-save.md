# R1577 · Save a first Music export through the track journal

The first load of a Music export without saved preparation analysed the waveform and saved the full library before it requested playback. The library actor also processes other registrations and load history.

The first export now uses the [background save worker](r1576-background-matching-saves.md). A single-track change uses the existing journal when it fits. The worker prepares a full save when the journal is full, the workspace uses an older schema or the source changes owners. If another write advances the library revision, the load retries the save with the current track owners and the waveform it already analysed.

The load verifies the exact audio and saves the waveform before it requests the deck stream. The change starts after Music returns the export. [R1569](r1569-mounted-streaming-replay.md) tracks the earlier cue delay between browser dismissal and cue entry.

## First export replay

The network-denied Mac replay used the authorised 64-minute R1235 mix. It removed the incoming track and exact content match from a disposable copy of the library. The Music provider supplied a local export and held it until the timer started. Both run orders used the same recordings and Mac Release builds.

| From export release | Baseline, seconds | Revised, seconds |
| --- | ---: | ---: |
| Deck request | 4.34 and 4.46 | 3.62 and 3.68 |
| Verified deck stream | 5.84 and 5.95 | 5.11 and 5.21 |
| Deck Ready | 5.85 and 5.96 | 5.12 and 5.22 |

The revised build reached Ready 0.73 to 0.74 seconds sooner. The first baseline check took 6.23 seconds. The two paired runs are the timing comparison. The Mac file cache could remain warm.

All four paired runs reopened the registration and load event, verified the source hash and frame count, and restored 388,437 waveform bins. The export was removed after playback opened. The looping deck matched 1,135,104 stereo frames against an independent stream.

## Focused checks

Five Mac Release tests passed across 11 cases. They cover the journal, full saves, staged registrations, concurrent writes and fallback load ownership. The first test run compared reopened bins with a compact snapshot that stores a waveform reference. The corrected check compares the reopened bins with a fresh analysis and verifies the saved reference. The iOS SDK parsed both changed Swift files.

Eight mounted loads with immediate replies and 100 ms holds restored all 388,443 saved waveform bins, 168 sections and eight cues. The looping deck matched 2,145,280 stereo frames with zero stream faults. The first changed headphone buffers arrived in 26.72 to 48.34 ms. All eight exceeded 16.67 ms.

`TestBuilds/r1577` retains the source patches, executable digests, first export probes and mounted replay logs. The archived workspace and R1235 fixture digests matched after the paired replay. The reported freeze, physical A10X response and eight-hour set remain open.
