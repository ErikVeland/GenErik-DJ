# R1218 · Keep the previous overview out of a new Music selection

When Music had no preview yet, the header showed the new track. The overview still showed the previous track and accepted touches. If a load started and stopped between touch events, its active ID disappeared before the release. The old gesture could then seek the stopped track.

The overview now waits for the selected waveform. The deck keeps its latest selection ID after cancellation. A gesture that spans a selection on that deck restores its original view if the same track is still loaded. A replacement load keeps its own playhead.

## Reproduce the unwanted seek

The Mac loaded a 16-second fixture at frame zero. A simulated touch began at 75% of the overview. The test selected a new item and cancelled it before the finger lifted.

| Touch on A | Original source frame after release | Revised source frame |
| --- | ---: | ---: |
| Held still | 529,200 (12 seconds) | 0 |
| Dragged to the middle | 352,800 (8 seconds) | 0 |

Two more cases started the touch during selection. The original moved the viewport. The revision kept it still.

All four cases then started a fresh touch on A. It reached frame 529,200 while B waited for a new selection.

Both decks showed 164 bright samples in the old overview during the wait. The revised overview had zero. Both showed the supplied preview and restored the previous display after cancellation. The test used the full waveform index. The first two test attempts used the opening bins and missed the waveform in the middle.

All 27 focused tests passed. Reverting only the app changes reproduced the old overview and both seeks. The restored code passed all four follow-up tests in `verify.log`. Seventeen of 24 existing deck images matched R1215 exactly. The largest difference in the other seven was two colour steps in 255.

## Check the 64-minute mix separately

The Mac used the [saved recording and loop](r1215-selection-layout.md). A cue on the playing deck fell due 4 ms after selection. The first 96 registered loads had 26 late cues and 81 long queue gaps. The previous run had five and 35. A late cue or long gap exceeded 16.67 ms.

Four new registrations used the same recording under a new Music ID. The host file cache could stay warm. Each had a gap of 19.04 to 23.55 ms across registration and the transport request. All four cues responded within 13.85 ms. The 20 repeats had eight long gaps and no late cues.

## Alternate the two versions

The Mac ran both test binaries against the same registered track. Four pairs of 48 loads used the same order of commands, highlights and initial cue states. Each version ran first twice.

| Measure | Original median | Revised median | Original worst | Revised worst |
| --- | ---: | ---: | ---: | ---: |
| Main queue gap | 15.59 ms | 15.34 ms | 32.98 ms | 24.52 ms |
| Cue due to SwiftUI callback | 12.71 ms | 12.50 ms | 17.55 ms | 17.47 ms |
| Pending view mounted | 7 ms | 7 ms | 10 ms | 12 ms |
| Source open | 15 ms | 15 ms | 20 ms | 20 ms |
| Transport commit | 49.20 ms | 47.35 ms | 93.51 ms | 61.56 ms |

The original had 60 loads with long gaps and four late cues. The revision had 45 and two. The last pair accounted for the difference. The first three pairs had 34 long gaps on the original and 38 on the revision. The fourth had 26 and seven.

Keep the change for correct display and touch handling. Timing varied too much to claim a consistent speed increase.

On the revision, 43 loads had a long gap before commit. Of those, 35 spanned both the deck request and the transport request. Five began at selection. Three loads had a long gap after commit. One load appears in both counts. The offline renderer reported no missing frames, read misses or I/O errors.

The Mac tests used simulated touches and a SwiftUI callback. Check both displays, physical touch and audible output on the A10X after the hold. Repeat cancellation with a held finger. Check the 64-minute mix with a loop on the other deck.

## Evidence

The private logs in `TestBuilds/r1218` use 35efba5ce and the patch beside each log. See `before.log`, `original.log`, `controls.log`, `trial.log`, `final.log`, `without.log` and `pixels.txt`. The timing records include `cold.txt`, `Verified-balance.txt`, `New-paired.txt`, `windows.txt` and the binary checksums. The first search for the Swift test helper failed. The comparison used the command from the local test process.
