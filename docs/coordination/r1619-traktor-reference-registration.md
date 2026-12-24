# R1619 · Keep Music registration responsive during Traktor refresh

The Traktor refresh checked the original collection on the library queue. When it found missing references, it encoded and saved the full library on that queue. A Music selection had to wait for the refresh to finish before it could register.

The refresh now checks the collection on a worker and saves changed references in batches through the existing playback journal. When the journal is full, a worker prepares the full save. The library queue commits the file replacement. A concurrent registration or edit causes the refresh to check the current library again. The active collection must still match before a batch can commit.

## Private comparison

The probe copies the archived 6,037-track library and its playback journal. It reads the original 5,996-entry Traktor collection. It opens the authorised R1235 peer before timing its Music registration. The probe requests registration once the refresh reaches its 64th matched track.

One case uses the warm copy as saved. Another removes 32 previously validated Traktor references from a separate copy. This reproduces the work of restoring those references. Both cases compare the reopened reference records, waveform metadata, user preparation and the new recording. They also verify the playback history.

| Case and order | Control registration | Revised registration | Control refresh | Revised refresh |
| --- | ---: | ---: | ---: | ---: |
| Warm, control first | 51.77 ms | 20.80 ms | 43.55 ms | 55.04 ms |
| Warm, revised first | 53.30 ms | 24.09 ms | 40.49 ms | 61.44 ms |
| 32 missing, control first | 2,494.01 ms | 18.42 ms | 2,487.37 ms | 162.19 ms |
| 32 missing, revised first | 2,418.86 ms | 18.57 ms | 2,417.96 ms | 159.81 ms |

In both runs with 32 missing references, the new recording registers before the revised refresh saves the references. The warm refresh takes 11.49 to 20.94 ms longer while it lets the registration go through.

## Full save and conflicting links

A separate check removes 250 references that still match exactly. The Music recording registers in 15.51 ms while the refresh takes 2.36 seconds. The workspace file identity changes, which confirms a full save. All 250 references, the new recording and the original preparation reopen together.

Of the 5,229 saved references, 118 have Music links that point to different entries in the same Traktor collection. The refresh keeps these references when present. It requires a unique match to recreate a missing reference. The first bulk probe removed 250 unfiltered references. Both builds restored 237, which was 13 fewer than the probe expected. The record includes both failed probe logs.

## Verification

Ten focused Mac tests passed. They check repeat import, restart recovery, original preparation, a concurrent key edit and playback journal recovery. The iOS SDK parsed the changed Swift source.

The 16 revised mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues. The peer matched 4,259,328 stereo frames with zero stream faults. All 386 checked headphone buffers matched after the fade.

The revised early Cue took 32.32 to 56.71 ms. A fresh control took 23.23 to 56.74 ms. The first partly open Cue took 56.71 ms in the revised run and 37.90 ms in its recheck. The early Cue remains above 16.67 ms. The registration comparison establishes the gain during Traktor refresh.

The reported freeze, physical A10X response and the eight-hour set remain open. The evidence folder `TestBuilds/r1619` holds the tested patch, fixture and binary digests, registration logs and mounted comparisons.
