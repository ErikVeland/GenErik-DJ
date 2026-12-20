# R1192 · Reopen all six long recordings

The last full analysis finished on the Mac. Hello Sailors produced 644 sections and 454 landmarks. The 251,348 bytes of JSON fit in a 54,335-byte record. The pool limit remains 65,536 bytes.

## Check the record and the grid separately

The Mac exported all six long recordings again. The Mac read each export 20 times. Each read recovered the original audio identity, sections, landmarks and IDs. The command line validator returned the same record name and bytes for all six. [Retro Party](r1187-long-record-ids.md) still requires the new reader.

The reader aligned the sections to the final grid. It omits a section if the aligned end does not follow the start. Hello Sailors kept 623 sections after alignment. The saved arrangement matched the direct result. It had eight suggested cues and 1,655,803 waveform bins. The preparation flag remains.

## Reopen the historical library

The Mac [simulated registration](r1169-offline-arrangements.md) of 48 historical recordings. The playlist and wider download lookups each took ten pages. Combined replies took ten pages in the storage test. Sections before rhythm took 14 pages.

After restart, the two orders gave identical audit flags, section counts and cue counts for each recording. Hello Sailors was the only change from the earlier 47 matches.

| Result | Count |
| --- | ---: |
| Deep rhythm over every frame, grid and waveform | 48 |
| Waveform bins | 6,460,856 |
| Arrangements with usable cue suggestions | 48 |
| Aligned sections | 2,794 |
| Suggested cues | 345 |
| Version 8 arrangements | 36 |
| Older version 6 arrangements | 12 |
| Preparation flags | 45 |
| Missing accepted keys | 4 |

The flags overlap. Every recording has at least one flag. The allocator tested empty cue slots. The replay cannot verify musical accuracy, live registrations, saved cue slots or playback on the iPad.

## Repeat the load after analysis stops

The Mac repeated the [64-minute loop test](r1190-cue-response.md) after the analyser stopped. Eight of 48 loads still had queue gaps above 16.67 ms. The longest took 20.44 ms. Four of 12 early cues exceeded 16.67 ms. The slowest took 14.08 ms to reach the handler and 21.27 ms to reach SwiftUI. All 36 cues during the first three playback updates reached SwiftUI within 14.99 ms.

The pending view took up to 13 ms to mount. Opening returned within 20 ms. Transport commit took up to 48.53 ms. The offline renderer reported zero missing frames, read misses and I/O errors. These results show that the delay can occur without the analysis job. They do not measure physical input, screen refresh or audible output.

## Evidence

The Mac used `af0e95e58` and the unchanged app source. The original analyser ran separately. See `TestBuilds/r1175/analysis.log` and `TestBuilds/r1187/Six.log`, `six-sources.sha` and `last-validated.sha`. The private folder `TestBuilds/r1187/last` contains `verification.csv`, `storage.log`, `split.log` and both lookup logs.

See `TestBuilds/r1190/Idle-summary.txt` and `Idle-ready.csv` for the load test on the same source.

The results stayed on the Mac. The iPad remains on hold. Verify the installed reader, actual audio identities, preparation and cue slots after the hold.
