# R1452 · Recover waveforms from retained iPad audio exports

The Mac checked 96 retained R156 CAF exports against their original receipts. Ninety-five files matched their receipts. Of the 33 receipts that matched a saved recording with a missing waveform, one had a different file digest. The replay excluded that file.

The replay copied the [R1265 workspace](r1265-private-waveform-replay.md) and ran with network access disabled. It checked each selected CAF's digest, sample rate, frame count and channel count against the saved recording. It used native waveform recovery for 31 registrations and local-media recovery for one. The first pass stopped after 20 recoveries because its harness expected only native registrations. The second pass used a fresh copy and exercised both paths.

The production reader reopened all 32 rebuilt waveforms with the expected bin count through the final frame. They cover 90.96 minutes of audio. All 32 appear in the saved Music download audit. The library metadata, performance file, 1,896 arrangement files and 135 existing waveform files stayed byte-for-byte identical.

| Measure | Before | After |
| --- | ---: | ---: |
| Complete waveforms across 6,036 recordings | 135 | 167 |
| Recordings that pass the saved R1265 preparation checks | 81 | 82 |

The [R1425 audit](r1425-original-pool-audit.md) found full current rhythm, keys and usable arrangements for all 32 recordings. It flagged missing bar analysis for 31 and a missing actionable cue for one. These preparation gaps remain open, along with the two full rhythm gaps outside this recovery.

`TestBuilds/r1452` holds the digest checks, replay source, logs and copied workspace. This recovery applies to the Mac workspace copy. Music playback from the current iPad downloads, the reported freeze and physical A10X acceptance remain open.
