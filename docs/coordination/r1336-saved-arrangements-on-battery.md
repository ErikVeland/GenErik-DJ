# R1336 Recover saved arrangements on battery power

[R1335](r1335-library-arrangement-recovery.md) let the library restore a saved arrangement before opening audio. On battery power, the structure pass stopped if the deck cache needed that restore. This happened even when the library had the reply on disk.

The idle library job now checks for a saved arrangement when it reaches a track on battery power. It requires a suitable temperature and enabled global analysis. It uses the same exact-audio checks and recovery writer as the normal library pass. A track that needs fresh analysis still waits for power. The existing playback and job ownership checks guard the write.

## Verification

The baseline stopped at the power check with a valid reply on disk. The idle library queue now restores sections on simulated battery power. The clock fixture and the private R1235 Music Box case both passed. The audio provider received zero requests to open either recording. With global analysis off or the thermal state serious, the queue kept the original reply and waited.

Two existing power tests assumed that structure analysis made the second audio open. The baseline reproduced all five failures on this Mac. Deep rhythm can also open the source on Macs with a Neural Engine. The tests now check which pass opens the source. The cancellation test stops structure analysis and checks that completed passes stay complete on resume.

All 34 focused tests passed. A separate private replay repaired one waveform. The replay reopened 152 full rhythm results, 143 saved grids, 138 keys and 80 full waveforms. It reopened all 152 arrangements with actionable cues, 1,838 sections and 1,156 suggested cues. The flags and counts for each recording matched R1335.

`TestBuilds/r1336` holds the source patches, binary digests and logs. The tests used archived replies and a simulated battery state on the Mac. Live catalogue coverage, offline Music playback and physical A10X acceptance remain open.
