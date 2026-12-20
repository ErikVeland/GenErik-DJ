# R1199 · Open saved Music downloads without an extra playback refresh

## Follow the saved track ID

A known Music download used two different paths. The detail pane opened Music directly. Loading by saved track ID first refreshed both decks. It then called the same Music loader. The [earlier trial](r1194-refresh-cost.md) changed a later refresh, after the app already owned the Music load.

A saved ID now opens a local Music download directly if Music holds the only copy. Explicit file URLs, managed files, deck clones and session recall keep their existing paths. The Music loader checks the live transport state before it accepts the load. The refresh before audio handoff stays in place.

## Balance the commands

The [selection comparison](r1197-library-request.md) ran each combination in a different process. The new Mac replay alternates both commands with and without a selected row in each process. Every command has each position once in 16 loads. Each pair of different commands occurs once within the four groups. The cue starts on and off equally often for each combination.

Use `TDJ_MIX_REPLAY_ROTATION` with a starting value from 0 to 3. Use a single registered recording and a multiple of 16 passes. Omit the highlight and command settings.

Each run used the same 64-minute recording, tablet history and four-second loop. The library had 6,036 tracks and 7,208 Music entries. The other deck received a headphone cue 4 ms after the load command. The first playback update had a 17 ms delay.

## Compare the same recording

Each comparison used four runs of 48 loads. The last comparison reversed the order of the four runs.

| Path | Median command CPU in ms | Median cue to SwiftUI in ms | Worst cue in ms | Cues above 16.67 ms out of 96 | Queue gaps above 16.67 ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| Saved ID, original | 0.71 | 18.26 | 23.91 | 56 | 50 |
| Saved ID, revised | 0.23 | 15.20 | 22.32 | 34 | 32 |
| Saved ID, reversed | 0.23 | 15.36 | 22.34 | 36 | 31 |
| Detail, original | 0.33 | 16.32 | 24.32 | 42 | 42 |
| Detail, revised | 0.20 | 14.93 | 24.76 | 35 | 32 |
| Detail, reversed | 0.31 | 15.80 | 24.28 | 36 | 32 |

The saved ID command used less CPU time in all eight comparisons with the original starting order. Cue response improved in six. Starting at position 3 gave a slower median both times. It rose from 15.02 ms to 16.61 and 17.91 ms.

The unchanged detail path also varied. The result supports removing the redundant refresh. It cannot attribute the full difference to the code change.

Across the 384 loads on the revised code, 141 cues and 127 queue gaps exceeded 16.67 ms. The longest cue delay took 24.76 ms. It included 18.40 ms before the handler and 6.36 ms before SwiftUI observed the change. The longest queue gap took 23.07 ms. Both occurred on the detail path with a selected row.

Pending mount took up to 13 ms, opening up to 23 ms and transport commit up to 49.21 ms. Five long gaps ended after commit. The Mac replay cannot establish when a physical touch becomes visible or when sound reaches the output.

## Check playback and recovery

The other deck kept its loop through all 576 loads. Each load retained the saved waveform, 168 sections and eight suggested cues. The offline renderer reported zero missing frames, read misses and I/O errors. All runs released their stream buffers.

The original replay passed 19 tests. The revised code passed 28. The Music test loaded audio from a saved ID and from a Music entry. Both produced nonzero samples. A further load attempt kept the same generation playing. The tests also checked queued starts, source replacement, recall and cancellation.

The iPad remains on hold. Repeat the comparison on the A10X with the actual library. Check both displays, physical input and audible output. The long set remains open.

## Evidence

The private Mac files in `TestBuilds/r1199` use `ed80f7058` and the patches beside the logs. See `balanced.log`, `direct.log`, the 12 replay logs, `compare.txt`, `compare-again.txt` and `combined.txt`. The three sample files cover separate analysis tests. The timed loads ran after those tests finished.
