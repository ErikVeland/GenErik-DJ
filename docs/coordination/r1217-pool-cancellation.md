# R1217 · Stop pool reads between tracks when playback starts

The app cancelled the lookup task when a DJ selected a track. Its file queue still read the rest of the page. Both Mac tests interrupted the first read. The worker then visited the other 15 tracks.

The queue now checks the task cancellation flag and playback protection before and after the read. It also checks between catalogue entries and between rhythm decodes. The current file read or decode can finish. Recovery writes keep their existing rules.

## Check cancellation and retry

Both tests now stop after one track. The retry finds all 16. All 24 focused tests passed twice on the revised code.

A temporary probe interrupted the file scan and the rhythm decoder in each of three saved libraries. It tested task cancellation and playback protection separately. All 12 cases stopped after one read. Each kept the library bytes, revision and page position. None wrote a partial arrangement. The crate test started at offset six.

The probe then reset each scan to the start. All three full scans matched [the previous results](r1216-check-saved-sections.md). The regular tests also replayed both reply orders through 99 temporary failures. The 152 recordings, 138 crate recordings and 48 historical registrations kept the same results. The crate replay kept 926 usable cues and 19 flagged recordings. It includes 39 simulated registrations.

## Check the ordinary load separately

The Mac loaded the saved 64-minute mix 96 times with a four-second loop on B. The cue on B fell due 4 ms after selection. The tests excluded the probe and the pool lookup.

| Mac measure | Median | Worst |
| --- | ---: | ---: |
| Main queue gap | 15.33 ms | 22.84 ms |
| Cue due to SwiftUI callback | 12.18 ms | 19.81 ms |
| Pending view mounted | 7 ms | 12 ms |
| Source open | 15 ms | 22 ms |
| Transport commit | 44.68 ms | 54.68 ms |

Five cues and 35 queue gaps exceeded 16.67 ms. Of those gaps, 31 began at selection and four began later before commit. The offline renderer reported no missing frames, read misses or I/O errors.

The ordinary load still misses deadlines. The tests do not show whether a pool read delayed the iPad. Check both displays, touch, audible output and actual pool adoption on A10X after the hold.

## Evidence

Private logs in `TestBuilds/r1217` use 31d32961d and the patch beside each log. The first test compile lacked the test import. See `before.log`, `original.log`, `final.log`, `compare.txt`, `probe-compare.txt`, `verify.log` and `Verified-balance.txt`. The final patch excludes the probe.
