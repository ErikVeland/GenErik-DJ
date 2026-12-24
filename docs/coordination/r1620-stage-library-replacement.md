# R1620 · Stage full library writes before commit

R1619 moved full library encoding to a worker. The library queue still wrote and replaced the workspace file. A Music registration that reached the queue during that write had to wait for it to finish.

The worker now writes and flushes a sibling staging file for an asynchronous full save. The library queue checks the current revision, workspace, journal and work gate before it replaces the library. The staged file keeps the workspace file permissions. An abandoned save discards its staging file.

## Private comparison

The Mac probe copies the archived 6,037-track library and original Traktor collection. It removes 250 references that still pass exact matching. Restoring this batch takes the full-save path. The probe confirms that the workspace file identity changes and checks every restored reference after reopening.

The probe requests registration of the authorised R1235 peer at the final work-gate check before the file replacement. It checks the original preparation, waveform metadata and playback history after the save.

| Run | Final check to refresh return | Music registration | Full refresh |
| --- | ---: | ---: | ---: |
| Initial control | 26.64 ms | 46.24 ms | 2,706.94 ms |
| Control first | 24.18 ms | 42.89 ms | 2,638.99 ms |
| Revised second | 7.70 ms | 27.77 ms | 2,616.43 ms |
| Revised first | 8.29 ms | 29.66 ms | 2,646.00 ms |
| Control second | 21.84 ms | 39.46 ms | 2,570.47 ms |

The registration finished 9.80 to 15.12 ms sooner in the two paired runs. The elapsed full refresh moved in different directions across the pairs. All five copies reopened with 250 restored references and the exact new Music registration.

## Audio during a full save

A separate probe runs the authorised peer's four-second loop while the refresh restores 250 references and registers the next recording. Both the master and headphone outputs matched 220,672 frames against an independent transport. The peer kept playing throughout the save and completed a loop wrap during the probe. The new registration and all references reopened with the exact preparation.

## Verification

Eight focused Mac tests passed across 13 cases. They cover the live library before commit, staged file cleanup after a newer edit, waveform saves and journal recovery. The iOS SDK parsed the changed Swift source.

All eight mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 2,127,360 stereo frames with zero stream faults. All 191 checked headphone buffers matched after the fade.

Early Cue took 34.61 to 53.87 ms in the mounted replay. All eight loads exceeded the 16.67 ms limit. The registration comparison measures the gain when a full save commits.

The reported freeze, physical A10X response and the eight-hour set remain open. The evidence folder `TestBuilds/r1620` holds the tested patch, fixture and binary digests, registration logs and mounted replay results.
