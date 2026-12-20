# R1174 · Analyse vocals in long mixes on the Mac

The Mac finished 30 of the 36 [missing arrangements](r1169-offline-arrangements.md). The private replay reopened 42 of 48 recordings with sections and suggested cues. These include 12 version 6 results. All 48 have deep rhythm and saved waveforms. Four lack an accepted key.

Three longer recordings reached the 45-minute limit for vocal recognition. Their lengths were 55.5, 60.38 and 76.97 minutes. Each had already passed the audio identity check. I stopped the private Mac job before it spent more time on the three longer mixes. The earlier results, failures and scratch files remain in `TestBuilds/r1169`.

## Mac batch analysis

For mixes longer than 45 minutes, the Mac batch analyser now reads ten minutes at a time. Each side gets up to 15 seconds of context. A phrase belongs to the interval that contains its midpoint. The recogniser uses the original frame offsets. A second pass reads only the requested regions.

The previous limit still applies to each conversion. The app keeps its original path. The Mac checks cancellation between windows and during conversion and inference.

Twelve focused checks passed. They include stereo offsets, cancellation, the cutoff and the 171,300,286 frames of the 64-minute recording. The first retry of The Wedding DJ reached vocal recognition across multiple windows.

## Separate export limit

A separate Mac check omitted vocal phrase recognition. It found 259 sections and 111 landmarks in The Wedding DJ. The arrangement passed the frame checks. Its JSON took 84,887 bytes. The shared record permits 65,536 bytes. This check cannot establish the final size with vocal phrases.

Check the complete result against the size limit. Verify that each accepted arrangement retains its original timing and provides usable cues after the app reopens it. Check which tracks the iPad registers and saves after the hold.

The private evidence includes `TestBuilds/r1169/snapD/storage.log` and `stopped.txt` in its parent folder. The checks in `TestBuilds/r1174` used `fe39e9199` with `windows.patch`. See `windows.log`, `after-sign.sha`, `first.log`, `Size.sha` and `size.log`. The first copy differed before signing. The retry used the matching signed executable. The size check used the separate optimised core in `Size.sha`.
