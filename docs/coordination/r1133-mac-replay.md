# R1133 · Mac replay and matching checkpoint

## 240 windowed loads

The source was `13106a4f1`. The Mac test used the production Mac animation settings and an offscreen 1112 × 774 window. It alternated two local copies of the same 64-minute mix. Both had the saved opening fingerprint and 171,300,286 frames. The peer played a four-second loop from Calling Africa. All 240 selections started in the expanded library.

The replay took 180.74 seconds. Each selection included 36 offline renders of 512 frames. The local provider, offline output and forced layout do not exercise the iPad Music service, physical touches, the display or audible playback. The selection count corresponds to a change every two minutes in eight hours. The elapsed test time does not cover an eight-hour set.

| Mac measurement from selection | Median | 95th percentile | Worst |
| --- | ---: | ---: | ---: |
| Pending view mounted | 7 ms | 9 ms | 9 ms |
| First layout complete | 26.87 ms | 31.23 ms | 36.05 ms |
| Decoder ready | 39 ms | 45 ms | 50 ms |
| Opening preview ready | 46 ms | 53 ms | 58 ms |
| Transport committed | 96.49 ms | 106.59 ms | 136.67 ms |

The two initial registrations had a worst transport time of 136.67 ms. The 238 repeat loads peaked at 115.98 ms. The median for the first 30 repeats was 100.41 ms. The last 30 had a median of 97.75 ms. Source resolution to decoder start peaked at 1 ms in the integer stage trace.

All 240 openings matched. There were no peer generation changes, source read misses, missing output frames or I/O errors. The sampled stream allocation stayed at 64 MiB and returned to zero on shutdown. Both the session and controller released. The Mac test process peaked at 358.1 MiB resident memory. Its sample groups after startup had medians of 284 to 289 MiB.

See `TestBuilds/r1132/stress-source.txt`, `stress.log`, `stress-rss.txt` and `verified.log`. The [queue test](r1131-playback-access.md) and [layout probes](r1130-pending-width.md) are separate workloads.

## Saved library at 19:37 Brisbane on 20 December

The [build 411 audit](r1112-analysis-readback.md) had 7,208 distinct Music entries. The Mac reader checked 851 pages against the saved audio identities. All 797 recordings through this batch checkpoint have exact results. The count includes six earlier exceptions with separate verified receipts.

| Deep rhythm status | Music entries |
| --- | ---: |
| Present at the audit | 4,514 |
| Exact private Mac result available since the audit | 972 |
| Pending Mac match | 600 |
| No Mac source candidate | 2 |
| No saved audio identity | 1,120 |

The 972 entries share 960 distinct rhythm records. The reader also accepted 1,728 arrangements with cue suggestions. These counts overlap. They do not confirm current device adoption or complete preparation. The batch continued from recording 798 of 1,360. No automatic delivery was enabled.

The private report is `TestBuilds/r1125/snap08 Music coverage.csv`. It includes the original audit flags for each entry. See `replay-snap08.log` and `snap08-summary.json` in that folder. The [crate report](r1123-verified-sections.md) covers the three requested playlists.

## Open checks

Keep the device hold in effect until Erik returns. Then verify the same audio identity and settings on the A10X. Measure visible pending feedback, worst display gap and touch-to-visible response while the other deck plays and loops. Check external output independently. Verify the adopted grid, key, waveform, arrangement and cue slots on the device. The eight-hour performance check remains open.
