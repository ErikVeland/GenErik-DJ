# R1198 · Keep valid analysis when another record needs a retry

## Reproduce a lost match

The Mac requested analysis for eight recordings in a temporary library. One request included valid rhythm and section replies for the first song. A record for the second song hit a rate limit.

The previous reader discarded the entire reply. The first song still lacked deep rhythm analysis and its arrangement file. The control with complete replies passed. This test reproduces a way to lose valid matches. It cannot establish how often this happened on the iPad.

## Keep the page position

The reader now keeps successful replies during temporary failures. These include rate limits, service interruptions, a busy zone and network errors. If a callback is missing, it checks the reported error for that record. If the server confirms that a record is absent, the reader can continue. An unexplained gap in a partial reply stops the import.

The reader still verifies each recording and checks the saved grid. It keeps the same page position until the request succeeds. The next request waits at least five minutes and respects longer server delays. Saving some matches can change which names the app needs on the next attempt.

Cancellation, a permission error or an authentication error prevents the reader from using the other network replies. A deck load during the request also stops the import. The [offline recovery](r1193-local-recovery.md) still checks saved originals against the local recording.

## Replay both orders

Ten interface tests and 11 core tests passed. The Mac then ran six comparisons with saved replies. Each set ran with rhythm and sections together and with sections first. Each order had a separate control on the same source. The tests used temporary files and simulated the end of the retry delay.

| Recordings | Temporary failures together | Temporary failures with sections first | Sections | Suggested cues | Tracks without flags |
| --- | ---: | ---: | ---: | ---: | ---: |
| 152 saved recordings | 17 | 31 | 1,838 | 1,156 | 70 |
| 138 crate recordings | 13 | 21 | 1,792 | 1,050 | 119 |
| 48 historical registrations | 6 | 11 | 2,794 | 345 | 0 |

The reader kept the cursor in all 99 cases. Every track matched both the new control and the previous run after the Mac reopened the library. The comparison checked grid changes, arrangement usability, section counts, cue counts and audit flags. Music Box (Remix) also recovered after waveform repair.

These results include simulated registrations. The [crate audit](r1172-crate-preparation.md) still has 19 recordings with flags. The replay cannot establish current pool contents, actual iPad adoption or offline availability. Check those after the hold.

## Evidence

The private Mac files in `TestBuilds/r1198` use `56e82a914` and the patches beside the logs. See `before.log` for the failure and `partial.log` for the first fix. The first storage test in `run-joint.log` supplied the delayed record by mistake. The cursor check caught it.

The corrected test uses `TDJ_POOL_PARTIAL=1`. See `verified.log`, the six `checked-` runs, the six `control-` runs, `controls.txt` and `compare.txt`. The tests sent no requests to the pool or the iPad.
