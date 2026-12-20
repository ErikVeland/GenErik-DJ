# R1160 · Let a Music load interrupt a shared analysis save

## Reproduction on the Mac

The [private catalog replay](r1153-saved-aac.md) checked matches in memory. A separate test saved the first playlist page with a matching rhythm result. It used three exact matches, 6,036 registered tracks and a disposable copy of the 34,771,859-byte library.

The baseline used `ed8061242`. A temporary callback marked the start of JSON encoding. The test asked the service to register the same 64-minute mix after 50, 200 and 50 ms. The audio opening was ready before the test. The request set the playback protection flag and cancelled the save task. It then registered the mix, saved a load event and reopened the library.

The library service previously encoded the whole snapshot on its serial queue. The task checked for cancellation before and after the encode. A new registration could wait seconds between those checks.

| Registration time in ms | Request 1 | Request 2 | Request 3 |
| --- | ---: | ---: | ---: |
| Original | 1,729.40 | 1,569.29 | 3,290.71 |
| Background worker | 71.22 | 89.65 | 81.67 |
| Worker with checks between tracks | 75.72 | 68.59 | 80.89 |

The worker alone took up to 3,466.07 ms after selection to finish the cancelled task. With checks between tracks, registration, history and task completion together took at most 159.94 ms. Six more requests started 21 to 1,205 ms into encoding. Their worst registration took 90.83 ms. All six finished within 182 ms.

These measurements cover library storage. The test forced a request during a save that started while idle. Playback already in progress normally prevents that save from starting. This delay does not explain the 13.23-second A10X display freeze.

## Save and retry

The shared analysis worker prepares the snapshot at background priority. It checks the playback flag and cancellation during validation and between tracks. The library service checks the revision before the atomic write. The service discards a late result if a new load or edit changed the revision. The pool can retry the same page.

An extra test registered the mix and wrote history without sending a cancellation signal. The revision check rejected the older save. Each interrupted run retained the original library file. The reopened library included both the new track and the event. An uninterrupted save took 4,608.68 ms and retained all three results after restart.

The final write still runs on the library queue. Cancellation cannot interrupt a file write in progress. The tests did not measure a load during that write.

## Regular Mac checks

All 31 focused checks passed. The optional private replay ran separately for both settings. The new tests checked the full encoded bytes with and without calibration. They also checked cancellation, retry, history, a manual grid and a repeat match.

The default scope applied 1,522 rhythm records and 1,728 arrangements with cue suggestions. The [wider scope](r1136-download-scope.md) applied all 1,523 supplied rhythm results and 1,774 arrangements with suggestions. The replay left the saved settings, public pool and iPad unchanged.

The separate [highlighted load replay](r1159-selection-layout.md) ran 120 selections while the other deck played a four-second loop. No pool save ran during that test. All openings matched. All 120 scheduled cues reached SwiftUI before commit. The renderer reported no read misses, missing frames or I/O errors. It released all 64 MiB of buffers.

| Mac measurement in ms | Median | Worst |
| --- | ---: | ---: |
| First layout | 17.45 | 23.46 |
| Pending view mount | 13 | 20 |
| Scheduled cue to handler | 19.11 | 25.34 |
| Scheduled cue to SwiftUI | 26.59 | 34.00 |

| Mac measurement in ms | Median | Worst |
| --- | ---: | ---: |
| Main queue interval through commit | 23.33 | 29.53 |
| Interval ending after commit | 9.66 | 17.68 |
| First transport commit | 67.65 | 72.99 |
| Repeat transport commit | 49.49 | 55.69 |

The longest interval started at selection in 118 of 120 loads. Check the first layout again. After the hold, verify actual touch response, both displays, first playable audio, output continuity and pool adoption on the A10X.

The private evidence in `TestBuilds/r1160` includes each revision, patch and log. See `before.log`, `worker.log`, `interrupt.log`, `late.log`, `focused.log`, `pool0.log`, `pool1.log`, `tabletCueDetailPool120.log` and `pool120.txt`.
