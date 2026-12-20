# R1176 · Draw the visible part of each waveform section

The overview drew all three waveform layers across the full width for each visible section. The colour clip concealed most of that work. The cost rose with the number of sections.

SwiftUI now draws the columns within each colour clip and keeps a point beyond each edge. The extra points preserve the slopes. The original rectangles set the colour boundaries. Views with up to three sections reuse the full paths. The background renderer keeps its original paths.

## Full vocal analysis

The Mac finished The Wedding DJ with 177 sections and 162 landmarks. Its JSON took 77,930 bytes. The [new writer](r1175-large-arrangements.md) kept all identifiers and timing in 18,269 bytes. The validator returned the same bytes.

The app reopened eight cue suggestions. This brings the private historical check to 43 of 48 recordings with sections and cues. Five long recordings remain.

## Matched images

The Mac used the original 333,030 waveform bins at 1,112 by 60 points and 2x scale. Each pair alternated the earlier and new drawing code 25 times. The test measured drawing from prepared layers through the image result. It excludes waveform preparation, display presentation and touch.

| Visible sections | Original median / worst, ms | New median / worst, ms |
| ---: | ---: | ---: |
| 0 | 1.70 / 1.95 | 1.69 / 2.13 |
| 3 | 2.25 / 3.20 | 2.26 / 2.71 |
| 4 | 2.38 / 2.91 | 1.81 / 2.26 |
| 16 | 4.28 / 5.43 | 2.10 / 2.72 |
| 177 | 29.75 / 32.47 | 5.24 / 6.06 |

The 259-section diagnostic without vocal phrases fell from 42.26 to 5.61 ms at the median. All 14 real waveform comparisons and ten controlled images matched byte for byte.

The first trial changed 45 pixels by one colour level in the background renderer. Further tests found two differences at 1.37x and two at 3x. The final change uses shorter paths only at 1x and 2x. Both scales represent each column exactly in points. All 14 focused checks passed. They included narrow clips, quiet gaps, partial data and motion across a loop.

## Separate 64-minute load replay

The Mac loaded the mix 40 times per route. The other deck played a four-second loop. This replay used the original 64-minute source and library without the new arrangement.

| Worst time in ms | Highlighted row | Saved ID |
| --- | ---: | ---: |
| Pending view mount | 16 | 7 |
| Source opening returned | 24 | 14 |
| Scheduled cue to handler | 16.26 | 10.72 |
| Scheduled cue to SwiftUI | 21.89 | 14.06 |
| Main queue gap through writes | 24.07 | 14.92 |
| Transport commit | 56.17 | 49.19 |

All handlers ran before commit. SwiftUI reported four changes after commit. The offline renderer reported no missing frames, read misses or I/O errors. Both runs released their stream buffers.

The largest gap began at selection. The first layout took 21.69 ms. Keep this delay open. Verify physical input, both displays and audible output on the A10X after the hold. The drawing comparison cannot explain the historical 13-second freeze.

## Private evidence

The first full export used `1654f90aa`. See `TestBuilds/r1175/full.check`, `first-validated.json` and `snapE`. The storage replay included the drawing changes. The new checks in `TestBuilds/r1176` used that revision with `exact.patch`. See `Vocal.log`, `RealExact.log`, the image comparisons, `exact.log` and `replay.txt`. The failed trials remain in `slice.log`, `canvas.log` and `native.log`.
