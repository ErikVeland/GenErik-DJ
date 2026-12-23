# R1525 · Save completed waveforms through the playback journal

[R1524](r1524-waveform-save-worker.md) moved full waveform save preparation off the library actor. A registration during the save still forced a second encode of the 39 MB library. The waveform save took 4.25 to 4.34 seconds in the contention probe.

The background worker now stores the full waveform in its existing cache file. It prepares a journal update with the compact track and any staged registrations. The actor checks the library revision again before the atomic journal write. If the revision changed, the worker retries with the current snapshot.

The first save, older library schemas and journals that exceed the 1 MiB budget use the full save path. This maintains the existing format and limits the journal growth from completed waveforms. A full save still consolidates the journal. The application also keeps the checks for an external write and a replaced recording.

The Mac comparison uses the full R1235 waveform decoded for R1524. Each run verifies the opening fingerprint and frame count against the private replay manifest. The test requests a second Music registration about 20 ms after it starts the waveform save. It reopens the disposable workspace and checks both registrations, both events and all 388,437 decoded bins.

## Contention comparison

The control uses the archived Release object from `d023f2ce`. Each run starts with the R1455 library file and journal. The reopened library contains 6,037 tracks and 262 events.

| Run | Registration wait | Waveform save elapsed | Journal after publication |
| --- | ---: | ---: | ---: |
| Control first | 20.88 ms | 4,396.61 ms | 0 bytes |
| Candidate second | 19.65 ms | 85.63 ms | 324,469 bytes |
| Candidate first | 21.70 ms | 85.44 ms | 324,469 bytes |
| Control second | 18.26 ms | 4,476.68 ms | 0 bytes |

The registration entered first in all four runs. Both candidate runs kept the original 39,498,403-byte library file byte for byte. The preliminary candidate run completed in 31.42 ms while the Mac built the app. In that run the waveform save finished first.

## Recovery checks

Ten focused Mac Release tests passed. The new recovery check covers a new workspace, an existing workspace and a journal above the size budget. It verifies both staged registrations, the completed waveform, the second preview and a later load event. The existing race checks verify that a concurrent grid edit and load survive the save. They also check that the writer rejects an external replacement.

Tests also cover changed recordings, mix hints, interrupted writes and journal replay. The changed source passed an iOS SDK syntax check.

## Mounted browser replay

Each Mac run used the partly open browser, the saved private mix and a four-second peer loop. The mounted slider made one first load and three repeats per run. This replay checks the handoff of an existing saved waveform. The contention probe checks the new save path.

Each timing cell gives the first load and the slowest repeat. Values are milliseconds from selection.

| Reply and order | Control cue | Candidate cue | Control full waveform | Candidate full waveform |
| --- | ---: | ---: | ---: | ---: |
| Held, control first | 24.76 / 50.85 | 46.44 / 52.53 | 118.72 / 117.93 | 124.86 / 124.82 |
| Held, candidate first | 33.43 / 46.39 | 45.69 / 38.52 | 119.80 / 122.73 | 130.55 / 117.05 |
| Immediate, control first | 43.70 / 74.55 | 52.13 / 52.88 | 80.98 / 58.53 | 82.36 / 61.99 |
| Immediate, candidate first | 45.98 / 53.59 | 44.15 / 39.85 | 81.05 / 63.01 | 76.18 / 58.58 |

With 100 ms held replies, the first headphone signal arrived 12.26 to 21.68 ms later in the candidate. The pending deck also mounted 8.13 to 11.23 ms later. Both changes preceded the Music reply.

With immediate replies, the first cue arrived later in one order and sooner in the other. The slowest repeat cue arrived 13.74 to 21.68 ms sooner in both orders. All 32 early cues exceeded 16.67 ms. All 32 loads restored 388,443 saved bins, 168 sections and eight cues. The playing deck matched 8,509,952 stereo frames with zero streaming faults.

## Decision

Keep the journal write for the measured save improvement. The held-reply first cue needs further investigation. It arrived before the incoming source opened and before waveform publication could start. The reported freeze, eight-hour set and physical A10X acceptance remain open.

`TestBuilds/r1525` holds the exact patch, binary digests, probe source, replay settings and logs. The repository check reports the same ten historical archive links as the control.
