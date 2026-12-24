# R1599 · Reuse the full check for a same-clock Music export

A temporary Music export can match the saved sample rate and frame count while its file bytes differ. The previous load submitted the old registration to transport. Its source check rejected the export. The replacement analysis then read the full file again.

The stream worker keeps the verification from a rejected private PCM export. Replacement analysis can reuse that result when the file still matches. A matching export continues from the same check into stream opening. The existing clock check sends a different-length export directly to analysis.

The check holds an open read-only file and records its file identity and change times. Analysis and stream opening check that same file before they reuse the result. The regular source path handles files that the app cannot verify as private exports.

The first trial verified the export before it published the loaded deck. In the warm check, all preview bins arrived in about 10 ms. The loaded waveform took 1.49 seconds. The earlier control took about 12 ms. The revised path checks the export in the stream worker after deck presentation.

## Private Mac replay

The replay uses the authorised 64-minute R1235 mix. A lossless WAV copy provides the older registration. The WAV and CAF both contain 171,300,286 stereo frames at 44.1 kHz. Their file digests differ. A four-second loop plays on the other deck. Ready time starts when the provider releases the export.

| Run order | Control to Ready | Revised to Ready | Full checks, control to revised |
| --- | ---: | ---: | ---: |
| Control first | 5.12 s | 3.53 s | 2 to 1 |
| Revised first | 5.11 s | 3.50 s | 2 to 1 |

Ready moved forward by 1.59 to 1.61 seconds. The full file checks read 1.37 GB per load, down from 2.74 GB. Each build decoded the replacement waveform once. Both builds reopened all 388,437 bins. The prior recording kept its grid, corrected key and manual cue loop.

Four warm reloads opened fresh copies of the already registered CAF. Both builds verified the full file once. The full waveform reached the loaded deck in 9.76 to 11.49 ms. Ready took 1.67 to 1.73 seconds across the four runs. Across the replacement and warm runs, the looping deck matched 2,097,664 stereo frames.

## Verification

Five focused Mac Release tests passed across 20 cases. They check same-clock replacements and the reuse of exact saved waveforms. They also reject changed files with the same size and modification time. The iOS SDK parsed the changed source files.

Eight ordinary mounted R1235 loads restored 388,443 waveform bins, 168 sections and eight cues per load. The playing deck matched 2,155,520 stereo frames with zero stream faults. Early headphone cue responses took 31.13 to 47.31 ms. All eight exceeded the 16.67 ms limit.

The repository check reported the same ten broken historical links. `TestBuilds/r1599` retains both source patches, executable digests and the offline replay logs. The reported freeze, physical A10X response and eight-hour set remain open.
