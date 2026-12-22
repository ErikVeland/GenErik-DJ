# R1369 Keep colour waveforms with their audio source

A Music replacement can keep the library track ID and have the same number of frames. The old cache used that ID for PCM files, completed bands and pending reads.

The Mac baseline reproduced two failures. A fresh reader drew the old bands before the replacement PCM existed. A reader with bands in memory kept them after the replacement PCM was ready.

Registered Music PCM now uses the source revision and opening fingerprint. Music with only analysed audio uses its content identity. The band reader and the deck use the same source identity, so the deck shows its regular waveform while it waits for matching bands.

A late job writes only to its own source file. An older Music export that still matches the saved analysis has a separate file while new analysis is pending. A managed track can finish its native opening waveform without replacing PCM from its managed audio.

The app cannot identify the recording in a legacy native PCM file by its size. It prepares a new file in idle time. Legacy files and files for earlier revisions stay on disk. Managed tracks without a Music registration keep their existing cache path.

## Mac verification

The private R1235 replay used the recording from [R1368](r1368-native-waveform-ownership.md). A same-length legacy file and an export verified against older analysis both supplied no bands to the current Music registration. Once the current cache finished, all 151,488 colour bins matched a separate decode. The deck also retained the saved grid, reopened all 21,985 base waveform bins and rendered audio on the same generation.

Ten focused tests passed across 14 cases. They cover a changed source revision, a changed fingerprint with the same revision, a late write, cancellation and the existing memory limit. Six Mac rendering cases passed. The changed Swift files also passed the iOS syntax check.

## Paired mix replay

The Mac loaded the 64-minute recording 16 times per version across both browser states and both run orders. Each load kept the exact 388,443-bin saved waveform. All peer audio frames matched, and both versions recorded zero PCM read misses, missing frames and I/O errors.

| Browser and pair | R1368 first cue (ms) | R1369 first cue (ms) | R1368 worst cue (ms) | R1369 worst cue (ms) |
| --- | ---: | ---: | ---: | ---: |
| Dismissal, first pair | 18.78 | 18.79 | 27.24 | 29.39 |
| Dismissal, reversed order | 22.55 | 28.40 | 28.82 | 28.40 |
| Already closed, first pair | 23.31 | 32.89 | 29.06 | 35.19 |
| Already closed, reversed order | 32.41 | 16.40 | 32.41 | 26.03 |

R1368 had 15 cues above 16.67 ms. R1369 had 14. The closed-browser first cue changed direction with run order. The dismissal recheck took longer on its first cue. Keep the cache fix for waveform correctness. The headphone deadline and physical A10X acceptance remain open.

The logs, render captures, tested source patch and binary digests are in `TestBuilds/r1369`.
