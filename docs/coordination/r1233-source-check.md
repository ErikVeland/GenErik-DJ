# R1233 · Why the original pool missed familiar tracks

The [original pool](global-analysis-pool-r569.md) contained 93,624 distinct audio identities. The saved library had 6,088 Music entries with a registered recording. Of those, 4,515 matched the original plan. The app already had deep rhythm for 4,513 of the matches. That left two new matches from the original plan.

A song can have several Music entries. The same plan covered 4,495 of the 6,036 distinct recordings in the saved library. The [earlier audit](r1229-library-coverage.md) counted 63 registrations outside the Music catalogue in the load replay.

## Compare the inventories

The Mac inventory contains 116,110 entries. Its file date is 10 November 2026 in Brisbane. The table groups Music entries by the date that Music added them. The last column counts entries that still lacked a deep result after the private replay.

| Registered entries | Entries | Same title and artist | Original plan | Deep at audit | Extra private matches | Still missing |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Before the inventory | 5,719 | 5,718 | 4,509 | 4,507 | 1,212 | 0 |
| After the inventory | 363 | 9 | 0 | 1 | 360 | 2 |
| No date | 6 | 6 | 6 | 6 | 0 | 0 |
| Total | 6,088 | 5,733 | 4,515 | 4,514 | 1,572 | 2 |

The app cannot use a title or a Music ID as proof of audio identity. None of the 7,208 Music IDs in the saved catalogue appeared in the Mac inventory. The comparison ignored case, accents, spaces and punctuation for the name count only.

The other 1,120 Music entries had no recorded audio identity in the audit. Of the 1,008 earlier entries, 1,006 had matching names. Of the 112 later entries, two had matching names. Only 48 had [older registrations](r1166-historical-audio.md). They still need a current identity check.

## Compare each recovered result with the earlier file

The [private batch](r1125-local-recovery.md) covered 1,360 recordings. The Mac excluded 253 with several candidate files and 196 without a corresponding path in the original plan. The remaining 911 had one file path and one plan identity each. All 911 predate the Mac inventory.

The Mac checked each archive digest and recording key. It checked both generation 14 results against their own audio identity and full frame count.

| Difference between the original plan and the saved audio | Recordings |
| --- | ---: |
| MP3 with fewer frames in the plan | 820 |
| MP3 with more frames in the plan | 87 |
| MP3 with equal frame counts and different hashes | 3 |
| M4A with 64 more frames in the plan | 1 |

The median absolute difference across 910 MP3 files was 17.41 ms. Even a short difference changes the identity. The path alone cannot establish whether the file changed between runs.

## Check the two missing recordings

Music added both entries on 18 November. Neither name appeared in the earlier Mac inventory, the 20 November full manifest or the Brightside inventory. The Mac checked available local files within 100 ms of each duration.

| Title | Artist | Candidates | Same frame count and sample rate | Verified results |
| --- | --- | ---: | ---: | ---: |
| LOW BUDGET VAGINA | Te$Fu | 23 | 2 | 0 |
| LOW BUDGET VAGINA, AMANDA | Karen & Dj Brownin | 72 | 0 | 0 |

The Mac used the playback reader for Music assets and the preparation reader. Both gave the same opening for all 95 candidates. No candidate matched its target. The Mac also decoded both candidates with matching frame counts in full. Neither produced the required hash. The positive control recovered the saved interval of Bucky Done Gun (GenErik Kaplermix).

The direct file reader gave a different opening on 49 of 53 M4A files. It agreed with the Music reader on 41 MP3 files and one AIFF file. Each reader repeated its own results on all 95 files. The direct reader also missed the Calling Africa control twice. The Music reader matched it and both 64-minute mix controls. Use the Music path for this comparison.

## Limits

These checks used local copies only. They establish no current server count, iPad adoption, offline availability or full waveform and cue coverage. Preserve the exact audio comparison and the current grid and key protections. Check the current registrations after the hold.

## Evidence

The comparison used the two R628 plan files that list the original rhythm identities. The [arrangement campaign](shared-arrangements-r628.md) used the same keys. A plan entry cannot prove that the service has an arrangement.

The private evidence in `TestBuilds/r1233` uses `b2becd3e2`. See `age.csv`, `intervals.csv`, `search.log`, `comparison.log`, `exact.log`, `verified.log` and the file digests. The 95 candidates exclude protected files. The full decode used the R1229 helper. Its core library matched the one in the opening tests.

An additional test tried to reproduce both identities for seven MP3 files. The first test process used 1.44 seconds of CPU time in 318 seconds. The Mac was busy. The test stopped before it wrote a result. See `spot.txt`, `priority.log`, `stop-check.log` and `partial.sha`.

Repeat this test when the Mac settles. The archive comparison above used the original files.
