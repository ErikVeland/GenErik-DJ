# R1189 · Continue the playlist scan without a waveform

## Reproduce the stop

The [saved playlist lookup](r1153-saved-aac.md) had 152 recordings with both a deep rhythm reply and an arrangement. The test copied those 152 tracks and their exact replies to a temporary Mac library. It withheld the waveform files.

Together, both replies worked for all 152 recordings. With sections first, the reader stopped at recording 99, [Music Box (Remix)](r1183-sections-first.md). The new downbeat required a change to the earlier sections. The app could not make a recovery copy because the library lacked its waveform. The error stopped the scan before it saved the page position.

This test reproduces a failure condition. It cannot establish whether the iPad has that waveform.

## Keep the recovery copy

The reader now checks for a missing file at the exact waveform path. It keeps the validated section reply and continues the page. The previous arrangement stays in place. Other errors still propagate. The app still needs a complete recovery copy before it replaces an existing arrangement.

With the file absent, the scan saved all 152 rhythm results. It recovered 151 usable arrangements and cue sets. The audit still failed for Music Box (Remix).

The test then restored the 80 available waveform files and restarted the model. The next successful scan received empty replies. It used the retained original and cleared the pending file. A failed network request can still delay a scan.

The two reply orders gave identical audit flags, section counts and cue counts. Both reopened 1,838 sections and 1,156 suggested cues on the 152 recordings. Music Box (Remix) kept 15 sections and eight cues. All 18 recordings with both section formats used version 8.

| Stored results | Count |
| --- | ---: |
| Full deep rhythm coverage | 152 |
| Arrangements with usable cue suggestions | 152 |
| Version 8 arrangements | 80 |
| Older version 6 arrangements | 72 |
| Waveforms available in the test | 80 |
| Missing key | 14 |
| Missing grid | 9 |
| No audit flags | 70 |

The groups overlap. The Mac results cannot verify the iPad library, actual cue slots, musical accuracy or offline playback.

## Regression checks

The four new cases failed on the earlier source. All four passed after the change. They cover both section formats with and without an original from an earlier run. The tests remove the earlier page position. They check the new position, the old cues before repair and the recovery archive after repair. All eight focused tests passed.

Both reply orders still recovered arrangements and cues for the [138 saved crate recordings](r1172-crate-preparation.md). Of those, 119 had no flags. These tests include 39 simulated registrations. The [historical replay](r1187-long-record-ids.md) reopened 47 of 48 arrangements. The Mac still needs the result for Hello Sailors.

## Evidence

The private files in `TestBuilds/r1189` use `212c863d` and the patches beside the logs. See `selection.txt`, `archive.sha`, `repairs.sha`, `baseline-split.log`, `missing.log` and `withoutWave-split.log` for the failure cases. See `final.log`, `final-joint.log`, `final-split.log`, `final-check.csv` and the crate and historical logs for the final comparison.

The Mac storage test accepts a `RepairedWaveforms` folder inside its private fixture. With sections first, it restores those files after shutdown and repeats the lookup with empty replies. No data went to the pool or the iPad.
