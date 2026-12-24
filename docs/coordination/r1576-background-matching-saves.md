# R1576 · Keep library matching saves off the Music registration queue

The matching pass could still write the full library on the same actor that registers a newly selected Music track. The private baseline registered a track about 30 ms after matching finished key analysis. Registration waited 2.08 seconds while the library save took 2.06 seconds.

Native and local matching now use the background save worker. A single track uses the existing journal when it has room. A source reassignment uses a full save so the two owners change in one transaction. The worker also uses a full save for an older workspace or a full journal.

The save checks the playback gate and current library revision before commit. If playback takes priority or another write advances the revision, matching can resume from the current workspace. The existing track rules preserve manual grid and key corrections.

## Private replay

The test used a disposable copy of the 6,036-track R1456 library. The matching pass read an exact lossless export from the authorised R1568 recording. The unrelated registration used the R1235 peer recording.

| Measure | Baseline | Revised |
| --- | ---: | ---: |
| Music registration | 2,083 ms in both runs | 23.94 to 28.36 ms |
| Initial matching save attempt | 2,062 to 2,069 ms | 15.03 to 43.16 ms |

One revised save finished before registration. The other finished on an idle retry after registration advanced the revision. Both results kept the grid, key and deep rhythm for 9,695,232 frames. They reopened all 21,985 waveform bins and the new recording and load event. The saved cue file matched its original bytes.

A separate pair started with a full journal. The probe cancelled matching as it requested the new registration. The baseline took 2,079 ms to register. The revision took 23.66 ms. The worker abandoned its first save after 36.21 ms. The idle retry kept the verified result and the new recording.

## Focused checks

Five Mac Release tests passed across ten cases. They cover the journal, source reassignment, staged registrations, saves that race another write and matching across battery and power changes. The iOS SDK parsed both changed Swift files.

Eight mounted R1235 loads restored all 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 2,142,720 stereo frames with zero stream faults. The first changed headphone buffers arrived in 29.35 to 55.40 ms. All eight exceeded 16.67 ms.

`TestBuilds/r1576` retains the measured probes, source patches, executable digests and mounted replay logs. The archived workspace and R1235 fixture digests matched after replay. The reported freeze, physical A10X response and eight-hour set remain open.
