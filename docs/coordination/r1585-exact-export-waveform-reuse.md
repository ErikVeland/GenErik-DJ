# R1585 · Reuse saved waveform bins for an exact Music export

A first load from a new Music entry could decode the full waveform before it found an exact match in the library. This happened even when that recording already had complete waveform bins and manual preparation.

The existing export worker checks the complete file. It can read saved bins when the import resolves to the same recording, the export is PCM, and the current decoder confirms the saved sample rate, frame count and channel count. The bins must cover the complete recording at the expected resolution. The regular load still checks that the verified file stays unchanged before it opens playback.

A different recording, incompatible dimensions or an unavailable waveform follows the regular decoder path. The import uses the same rule to choose the library entry and retain its preparation.

The mounted mix from R1235 has a different frame count from the saved entry in the older archive. The exact-match replay seeds preparation from an earlier decode of the same authorised export. It tests a new Music entry for that export with a saved manual grid, key and cue loop.

The first control reached Ready. The headless probe then failed because it expected a complete waveform in the deck model. The revised probe uses the normal saved-waveform reader to verify those bins after it records Ready. The probe runs without a mounted screen.

## Exact alias replay

Both run orders used the authorised 64-minute mix. The control matches `df9c6f5b`. Each run started without a registration for the new Music entry. The earlier export registration and saved waveform were in the local library.

| Run order | Export release to Ready, control | Export release to Ready, revised |
| --- | ---: | ---: |
| Control first | 3.38 s | 1.76 s |
| Revised first | 3.40 s | 1.56 s |

The deck reached Ready 1.62 to 1.84 seconds sooner. The revised build reused the saved waveform and linked both Music entries to the prepared recording. The four loads kept the manual grid, corrected key and cue loop. Each run verified the complete export once and reopened all 388,437 waveform bins.

## Export without saved preparation

The revised build took 3.45 seconds to reach Ready in the initial comparison. The control took 3.27 seconds. The full-file check accounted for 143 ms of the 186 ms difference. In the recheck, the revised build reached Ready in 3.35 seconds between controls of 3.20 and 3.38 seconds. Each unmatched run decoded the waveform.

All nine export runs matched the same complete waveform and 2,359,296 stereo frames from the playing deck. Each run reopened its load event.

## Focused checks

Five Mac Release tests passed across 13 cases. They cover an exact match, a different recording of the same length, mismatched dimensions, a missing waveform file and same-size changes after verification. They also check the saved manual grid, corrected key and cue. The iOS SDK parsed the changed source files.

Eight mounted loads with immediate and held Music replies restored 388,443 waveform bins, 168 sections and eight cues. The playing deck matched 2,150,912 stereo frames with zero stream faults. The changed headphone buffers took 31.99 to 52.91 ms. All eight missed the 16.67 ms limit.

The first build rejected the waveform lookup callback because it could outlive the worker cancellation check. The revision keeps that lookup within the worker call.

The local evidence stays in `TestBuilds/r1585`. Physical A10X response, the reported freeze and the eight-hour set remain open.
