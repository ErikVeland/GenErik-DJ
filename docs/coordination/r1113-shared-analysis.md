# R1113 · Exact catalogue matching, 19 December 2026

## What the numbers mean

The 93,624 identities in the [Production seed](global-analysis-pool-r569.md) describe distinct recordings with rhythm analysis. An arrangement has its own versioned record. The [arrangement campaign](shared-arrangements-r628.md) had 42,525 verified Production receipts. Every receipt specified version 6. Build 418 requested only version 8.

The [saved 411 audit](r1112-analysis-readback.md) held 6,036 distinct recordings. Of these, 4,495 matched the seed plan and 1,675 matched arrangement receipts. Most matching recordings already had deep analysis. Only two of the 1,574 Music entries missing deep results matched the plan. Another 1,120 entries had no registration to compare.

## Lookup and adoption

The previous search restarted hourly and after each launch. It checked up to 16 records per automatic sync and prioritised rhythm misses. Even one successful sync per minute could cover only 960 names before the reset.

The app now checks rhythm and sections together. It saves the next position after each successful page. An unfinished page can repeat after interruption. The hourly wait starts after the last page. While idle, the app can check another page between private syncs. It waits three seconds between these pages. It keeps the existing opt-in, request limit, timeouts and error backoff. Playback cancels outstanding work. Library validation checks for cancellation before each track.

The reader requires the exact decoded audio hash, sample rate, channel count and frame count. It prefers version 8. It accepts only validated automatic version 6 sections as a fallback. It aligns them to the local grid, retains locked corrections and generates automatic cue suggestions. The cache records the original version so a later version 8 result can replace the fallback. The publisher still requires current results.

## Mac evidence

Fourteen focused tests passed. The tests covered opt-out, simultaneous results, interrupted adoption, restart, a version upgrade, protected tracks and manual corrections. The offline replay used the saved 409 Music catalogue and the 411 workspace. It checked 851 pages with at most 16 names each. It used the saved Production receipts to verify the local arrangement files. The rhythm test used the corresponding saved Mac archives.

| Input | Missing deep matches | Recordings with usable sections and suggested cues | Music entries for those sections |
| --- | ---: | ---: | ---: |
| Public seed plan and verified arrangements | 2 | 1,548 | 1,569 |
| Separate local Brightside files | 103 | 184 | 186 |

These counts overlap. The local files cover 22 of the 80 registered crate tracks missing deep analysis. The seed plan covers none of those 80. The Mac retains the 103 verified archive pairs in the private folder `TestBuilds/r1113/local/archive`. No results were sent. See `TestBuilds/r1113/compare.log`, `replay4.log` and `local4.log`. The replay test reads the directory specified by `TDJ_POOL_AUDIT_FIXTURE`.

The private reports are `TestBuilds/r1113/Crate matches.csv` and `TestBuilds/r1113/Library matches.csv`. They list 138 distinct crate entries and all 7,208 Music entries. The separate local files matched 15 of 46 missing deep results in H&D 00 Floor Run, seven of 34 in FNAF 00 Floor Run and none of four in FNAF Priority Requests. The 15 unregistered requests still need audio identities.

## Device checks after the gig

Verify the signed app's CloudKit environment and the user's opt-in state. Check an exact public match and a known miss. Interrupt a page with a load. Check the saved cursor, grid, waveform, sections and actionable cues after restart. Repeat the crate audit separately from timed playback. The offline replay cannot show current CloudKit availability, device adoption or musical accuracy.
