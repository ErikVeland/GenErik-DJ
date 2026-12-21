# R1224 · Keep the service delay after a local write fails

An idle pool read could shorten the delay that the service requested. The same save failure during automatic sync could leave the page ready for immediate retry.

The Mac created a directory at the destination for a track arrangement. This let the app save rhythm data but blocked the arrangement write. A partial reply returned valid rhythm and sections. The service fixture asked for a 601-second wait on the other version of the sections.

## Check both callers

A temporary probe supplied local replies to the idle task. It also called the reader that automatic sync uses. The test checked the next retry time without waiting for the timer to expire.

| Path | Reply | Original delay in seconds | Revised delay in seconds |
| --- | --- | ---: | ---: |
| Idle task | Complete | 300 | 300 |
| Idle task | Partial | 300 | 601 |
| Direct read | Complete | 0 | 300 |
| Direct read | Partial | 601 | 601 |

The common reader now keeps the later of the existing retry time and five minutes after the save failure. It still reports the error. Task cancellation and playback protection do not set a save delay. The change keeps the existing consent, identity and playback checks.

After removal of the probe, 24 focused tests passed. Five passed again in a separate run. The storage tests used complete and partial replies for versions 6 and 8. They simulated recovery with and without a connection.

No early retry reached the lookup. No failed write advanced the cursor. After restart, the app recovered the sections and the first cue from the retained reply.

## Check saved matches

The two tests that need private files ran separately. The catalogue test accepted all the supplied rhythm records. The crate copy had 80, the other set had 152 and the historical set had 48.

The storage test ran each library twice. It received rhythm and sections together on one pass and sections first on the other. The test simulated 99 record failures. All six results matched [R1221](r1221-empty-sections.md) for timing, section counts, usable cue counts and audit flags.

In the crate copy, 58 recordings already had deep rhythm. The other 80 received it. All 138 had usable cues, with 926 in total. The audit still flagged 14 keys, one grid and four preparation results. Two of the four also had a deferred flag. This copy includes 39 simulated registrations.

The first comparison used an earlier crate library with four extra preparation flags. The other set lacked 80 waveform repairs. One arrangement stayed unresolved when sections arrived first. With the matching inputs, the offline retry restored that arrangement without a new reply.

## Evidence and limits

The private logs in `TestBuilds/r1224` use 2bfbf3aaa and the patches beside them. See `before.log`, `after.log`, `final.log`, `recheck.log` and the three `audit-` logs. The first storage run used the `final-` prefix. The six matched runs use `matching-`. The report script initially tried to display the wrong file after comparison. The second comparison reproduced `matching.txt`.

The tests used temporary libraries. The retry time belongs to the current app session. These tests cannot establish whether a write failure caused a particular missing match on the iPad. Check live replies, actual registrations and saved preparation after the hold. See the [build 411 device audit](r1112-analysis-readback.md) for the distinction between Mac analysis and installed results.
