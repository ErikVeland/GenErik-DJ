# R1334 Keep arrangement replies through a rhythm upgrade

[R1333](r1333-pool-rhythm-upgrades.md) lets the catalogue replace eligible older rhythm with the current result for the same audio. The arrangement reader kept unaligned replies while rhythm was missing. It discarded them if any rhythm result already existed. The aligned cache can have fewer sections than the original reply. A later rhythm upgrade can need those sections again.

The reader now uses the same upgrade policy to decide when to find, retain and remove an original arrangement reply. It keeps the original until the current rhythm and compatible arrangement are saved. It requests another copy when the original is missing or fails validation. The reader still checks the exact audio, preserves saved corrections and waits for a valid recovery copy before replacing an arrangement.

The focused checks use version 6 and 8 replies with an older rhythm result. They cover a saved original, a missing original and a damaged waveform that delays the write. The private R1235 replay uses the copied catalogue from R1333. It receives the archived arrangement replies first and the exact rhythm replies on a later scan.

## Verify save and recovery

The baseline failed all six new focused cases. It retained 126 of 139 originals in the private replay. The missing 13 matched the recordings with a seeded older rhythm result. The fixed reader retained all 139 originals in both sections-first replays. One replay retried 31 simulated record failures.

The focused checks start with an aligned cache that contains one section. After the rhythm upgrade the reader reopens two sections from the original reply and places the suggested cue at frame 44,100. The damaged-waveform cases keep the prior cache until repair. After repair they realign the sections from the saved reply during an offline retry.

All 27 focused tests passed. Four private replays agreed for each recording, including when the two kinds of reply arrived together. The audit reopened 152 full rhythm results, 143 saved grids, 138 selected keys and 80 full waveforms. It also reopened 152 usable arrangements and actionable cue sets, with 1,838 sections and 1,156 suggested cues.

`TestBuilds/r1334` holds the exact source and test patches, archive checks, binaries and replay logs. These checks use local archived replies. Live catalogue coverage, offline Music playback and physical A10X acceptance remain open.
