# R1593 · Check the export clock before opening the old recording

[R1592](r1592-journal-music-relinks.md) measured two complete file checks when a Music entry still pointed to its old recording. The first transport request rejected the changed export. Analysis checked the same file again, relinked the entry and supplied the proof for playback.

For a temporary PCM export, the load now reads the sample rate and frame count on the file worker before submitting the existing recording to transport. When either value differs, the load goes directly to full export verification. The app still checks the complete file before adopting its waveform or playing it. A matching or unreadable header leaves the usual source check in place.

## Private replay

The replay compares `617c381c` with the revised source. The older Music registration has 171,303,025 frames. The authorised R1235 export has 171,300,286 frames. Both use 44.1 kHz. The same 64-minute mix loads beside the same playing loop in both run orders. A warm run starts with the Music entry already linked to the exact prepared recording and supplies a fresh copy of the export.

| Run order | Control to Ready | Revised to Ready | Full file reads, control / revised |
| --- | ---: | ---: | ---: |
| Control first | 3.48 s | 1.76 s | 2 / 1 |
| Revised first | 3.48 s | 1.74 s | 2 / 1 |

The relink reached Ready 1.72 to 1.74 seconds sooner. The clock check, including its wait on the file queue, took 0.84 to 0.92 ms. Each revised run skipped the old recording's failed transport attempt and verified all 1.37 GB of the current export once.

All four relinks reopened 388,437 exact waveform bins with no fresh decode. Both recordings kept their preparation, the load event reopened and the playing deck matched all 1,048,576 stereo frames across the four loads.

The warm export still received one full file check. It reached Ready in 1.70 seconds on the control and 1.66 seconds on the revised build. The revised clock check took 0.52 ms. Both runs reopened the exact waveform and matched another 524,288 stereo frames from the playing deck.

## Verification

Six focused Mac Release tests passed across 14 cases. They cover the PCM clock check, source changes that keep file size and modification time, exact relinking, cached playback and cancelled load ownership. The iOS SDK parsed both changed source files.

Eight ordinary mounted loads with held and immediate Music replies restored 388,443 bins, 168 sections and eight cues. The playing deck matched 2,148,864 stereo frames with zero stream faults. The first changed headphone buffers took 34.64 to 54.88 ms. All eight exceeded 16.67 ms. The early cue deadline, reported freeze, physical A10X response and eight-hour set remain open.

`TestBuilds/r1593` retains the exact patch, executable digests and replay logs.
