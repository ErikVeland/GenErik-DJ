# R1621 · Keep Music registration responsive during catalogue refresh

A fresh Music catalogue checks which saved tracks still have playable sources. The library queue scanned the workspace, encoded the updated library and saved unavailable records to the recovery archive. A selection waiting to register could spend seconds behind that work.

The worker now checks audio availability and prepares the archive and library files. The library queue checks the current revision and stored files before it publishes the archive and replaces the library. A newer revision triggers another check. Tracks with a new or changed Music registration after the refresh begins stay in the library.

The archive contains the saved track data, including its preparation. The library commits the removal only after the archive is in place. A failed library replacement removes the archive from that attempt.

## Private comparison

The Mac probe uses copies of the 6,037-track workspace and its playback journal. It checks the saved catalogue of 7,208 Music entries and uses the workspace's existing managed audio copy. One unavailable track stays pinned. The probe registers the authorised R1235 peer six milliseconds after it starts the catalogue check.

The test catalogue predates the added Music link. Every run checks that the new link and the pinned track survive. It also compares all archived records, the original preparation and the playback history after reopening.

| Cold case and order | Control registration | Revised registration | Control refresh | Revised refresh |
| --- | ---: | ---: | ---: | ---: |
| Control first | 2,496.17 ms | 17.23 ms | 2,485.65 ms | 2,515.24 ms |
| Revised first | 2,466.06 ms | 16.72 ms | 2,457.72 ms | 2,392.25 ms |

Both revised registrations finish before the cleanup commits. All 63 archived records match the saved records. The first control discovered the stall and registered in 2,601.30 ms.
The revised cleanup takes 2.39–2.52 seconds and lets Music registration proceed during that time.

The warm test repeats the catalogue check after cleanup. All four warm runs leave the saved library file byte-for-byte intact.

| Warm case and order | Control registration | Revised registration | Control refresh | Revised refresh |
| --- | ---: | ---: | ---: | ---: |
| Control first | 46.57 ms | 17.49 ms | 30.26 ms | 24.97 ms |
| Revised first | 54.38 ms | 19.25 ms | 36.60 ms | 27.01 ms |

## Failed replacement

A separate probe puts a directory at the library path in a disposable copy. The replacement fails. All 6,037 tracks remain in the live snapshot, and the previous library bytes and journal match. The app removes the staged files and rolls back the archive from that attempt.

## Verification

Eight storage tests and three interface tests passed on the Mac. They cover the registration race, pinned audio, journal recovery, denied catalogue access and deferred cleanup during playback. The iOS SDK parsed the changed Swift source.

The eight mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues each. The playing deck matched 2,137,600 stereo frames with zero stream faults. All 209 checked headphone buffers matched after the fade. Early Cue took 25.99–49.94 ms against the 16.67 ms limit.

The reported freeze, physical A10X response and eight-hour set remain open. The evidence folder `TestBuilds/r1621` holds the tested patch, fixture and binary digests, archive checks and replay results.
