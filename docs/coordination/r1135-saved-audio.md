# R1135 · Recover the saved MP3 interval

The Mac batch found two more reasons why a saved Music identity can miss the [shared analysis catalogue](r1113-shared-analysis.md).

1. **Extra audio after the saved end.** Bridge Over Troubled Water had a short duration tag. The private stream contained 9,824 extra frames after the saved interval. The previous reader rejected the tail before it checked the complete audio hash.
2. **Partial silent ending.** One decode of Can't Afford It All (Kygo Remix) returned 512 of the final 529 silent frames. The saved hash matched after the missing 17 frames were restored in a private copy.

Each Mac recovery read now requests the saved interval plus two packets. The reader still rejects an excess of more than four packets. A stale short tag permits a retry only when the packet copy supports the saved duration or passes the existing tolerance check.

The 17-frame case requires a 44.1 kHz stream, a start at frame 1,056 and a final packet with 512 frames. The last 529 available frames must be silent on both channels of a stereo file. A single nonzero sample blocks the repair. The reader retains the three-attempt limit. It accepts only a complete match on the file hash, frame count, sample rate and channel count.

This change applies to private Mac recovery. The original audio, iPad playback path and shared catalogue remain unchanged.

## Checks

The baseline was `9c2445b13`. The original reader accepted one of eight selected recordings. A controlled test reproduced the 17-frame rejection. The revised reader matched all eight recordings in two separate runs. The test also rejected an active ending and incorrect offsets.

The [playback replay](r1134-source-handoff.md) uses 171,300,286 frames for the mix. The saved analysis uses 171,303,025 frames. The Mac test checks each against its own reference. The opening fingerprint alone cannot approve a shared result.

The private logs are in `TestBuilds/r1134` and `TestBuilds/r1135`. Compare `previous.log`, `original.log`, `check-1.log` and `check-2.log`. The helper and core module checksums are in `checksums`. The original test failure is in `before.log`. The trial that bounded only retries is in `first.patch` and `first.log`.

All six Mac tests passed with the first read bounded. All 30 real files matched. The reader rejected an incorrect hash and left no candidate file. See `bounded.patch` and `bounded.log`.

The private archive contains verified results for all 939 recordings through this checkpoint. The saved library has 1,102 matching rhythm records covering 1,115 Music entries. The playlist replay applied 1,101 records. The coverage check caught the difference. Windowlicker has a local Music source outside every playlist. See `TestBuilds/r1125/replay-snap10.log` and `snap10-summary.json`.
