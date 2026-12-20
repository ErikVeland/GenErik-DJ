# R1177 · Load the prepared 64-minute recording

The saved audio for *22: GenErik in the Open Air II* has 171,303,025 frames. Its Music playback opening has 171,300,286 frames. The Mac checked the complete file digest against the deep archive. It checked the playback length and opening fingerprint separately.

The deep result covers 131 windows and all 171,303,025 frames. It has no replacement grid candidate. The first test incorrectly required an accepted replacement. The new test checks the deep result and confirms that the grid stays the same.

## Read the complete arrangement

The full Mac analysis produced 173 sections and 119 landmarks. The original JSON exceeded the pool limit by 1,921 bytes. The new record used 15,782 bytes. The reader restored the exact arrangement and the validator returned the same bytes.

Both catalogue modes matched the two saved Music entries to one recording. Alignment to the saved grid left 168 sections and 119 landmarks. The app restored eight usable cues. The first audit still requested a new bar analysis. This recording is separate from the [48 historical recoveries](r1176-section-drawing.md).

The earlier automatic grid uses bar version 1. A private analysis of the exact CAF updated it to version 2. Its BPM differed by 2.84 × 10⁻¹⁴. This exceeded the initial check of one unit in the last place.

The anchor stayed at frame 529074. All 6,473 beats rounded to the same source frames. The private replay retained the original grid exactly. The key stayed the same. The final storage audit reported no issues.

## Compare on the Mac

The [new drawing code](r1176-section-drawing.md) reduced the median for 173 sections from 26.73 to 4.76 ms. The worst time fell from 29.28 to 5.19 ms. The test used the real 388,443 bins and alternated 25 draws per version. All seven image pairs matched byte for byte.

The new replay accepts a registered local source, its saved waveform and an optional arrangement. It checks the display copy while the saved waveform loads. It also checks audio identity, grid, key, section version and usable cues.

The private workspace had 6,036 tracks, 7,208 Music entries and 69 playlists. Only the local playback file and its matching revision replaced the device source for the selected entry. The same four-second loop played on the other deck. Each row covers 40 highlighted selections and 40 selections by saved ID. The second pair reversed their order. The last pair used the updated bar analysis.

| Worst time in ms | Pending mount | Opening returned | Cue to handler | Cue to SwiftUI | Main queue gap | Transport commit |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Deep and waveform | 10 | 19 | 14.78 | 19.87 | 19.73 | 52.18 |
| Add arrangement | 8 | 16 | 14.15 | 23.10 | 23.54 | 60.01 |
| Update bars and keep the grid | 8 | 17 | 17.30 | 24.83 | 24.15 | 59.24 |

The first highlighted control had 50 display bins while the stored track still had none in memory. All 160 loads with an arrangement showed 168 sections and eight cues. All 240 cues reached SwiftUI before commit. The offline renderer reported no missing frames, read misses or I/O errors. All runs released their stream buffers.

The slowest response on the fully prepared mix came from a cue due 20 ms after selection. Profile the handoff with the saved arrangement present. These checks cannot establish physical touch response, display timing or audible continuity. Verify both displays and the full set on the A10X after the hold.

## Evidence

The private files in `TestBuilds/r1177` include `plan.log`, `run.sha`, `open-air.log`, `observed`, `bar.log`, `beat-check.json` and `one/storage.log`. The analyser used the R1175 runner. The separate bar check used the optimised core in `Update.sha`.

The replay used `484b5af6f` with `visible.patch`. Six focused checks passed. See `visible.log`, `drawing.diff`, `control.txt`, `with-sections.txt` and `retained-timing.txt`. The earlier failed checks remain in `profileCheck.log` and `updated.log`. Two further runs of the original new-registration test passed with 32 loads.
