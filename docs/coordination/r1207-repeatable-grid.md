# R1207 · Keep the same beat grid when analysing a recording again

The public catalogue matches the audio digest, sample rate, frame count and channel count. A saved arrangement also checks the timing on the deck. Two analyses of the same recording could give slightly different timing. This made the app reject a saved arrangement even though the pool still matched the file.

## Reproduce the miss

Each Mac process analysed the pickup clock recording three times. The test encoded a shared intro, resolved the reply and saved the arrangement with the first grid. It then checked the rhythm name, the shared intro and the saved arrangement against each new analysis.

| Six fresh processes per version | Original | Revised |
| --- | ---: | ---: |
| Different first grids | 6 | 1 |
| Repeat rhythm names that matched | 12 of 12 | 12 of 12 |
| Repeat structure replies that matched | 12 of 12 | 12 of 12 |
| Repeat checks that accepted the saved arrangement | 10 of 12 | 12 of 12 |

The original tempo ranged from 119.99999999999997 to 120.00000000000003 BPM. These differences cannot account for audible drift on this recording. They matter for exact comparisons.

## Keep the order of the detected attacks

Both detectors produce attacks in time order. The old fitter grouped them by beat in a dictionary. Each pass could add the weights in a different order. This changed the last digits of the result.

The fitter now keeps one entry per beat in time order. A stronger attack replaces the current choice. Equal weights keep the first attack. All six new runs started at 120 BPM and frame 11024.99999999996. The match rules, manual grids and existing records stay unchanged. Reanalysis can still differ from an older saved grid.

## Check the saved replies

Fourteen focused Mac tests passed. Six storage replays matched [the earlier results](r1201-effective-cues.md) for every track, timing check, deck slot count and audit flag. The tests covered both reply orders and all 99 simulated failures. The temporary decks kept 926 usable cues across 138 crate recordings. The 19 audit flags remain. The crate replay included 39 simulated registrations.

Private evidence in `TestBuilds/r1207` uses `9886cf119` with the patch beside each log. See `old-1.log` for the first failure and `control-4.log` for the failure with the published reply. See `final.log`, the six `change` logs and `compare.txt` for verification.

The tests used local files. They cannot establish how often this miss occurred on the iPad or how many published results reached it. Keep the gig hold in place.
