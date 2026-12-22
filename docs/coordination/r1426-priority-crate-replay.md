# R1426 · Reopen the priority crates through the app

The Mac reopened complete rhythm, waveforms, arrangements and actionable deck cues for 99 saved registrations across the three priority crates. This includes all 52 registered entries in FNAF 00 Floor Run. The earlier fixture passed the same checks for 138 recordings, including 39 simulated registrations.

## Saved registration replay

The test matched the 99 R1177 recordings to R1172 using the audio digest, sample rate, frame count and channel count. It used the R1177 registrations and preparation. It took the waveform files and shared replies from the private R1172 fixture.

| Crate | Entries | Saved registrations | Full rhythm, waveform, arrangement and actionable cue | No audit flags |
| --- | ---: | ---: | ---: | ---: |
| H&D 00 Floor Run | 59 | 47 | 47 | 38 |
| FNAF 00 Floor Run | 68 | 52 | 52 | 41 |
| FNAF Priority Requests | 25 | 10 | 10 | 7 |

The counts overlap across crates. The 99 distinct recordings have 1,131 sections and 738 suggested cues. Eleven recordings lack a selected key. One lacks a grid. Eight still have a preparation flag. The app changed one automatic grid and preserved corrected keys and protected grids.

## Reply order and earlier registrations

The storage test injected the saved replies, shut down the model and reopened the workspace. It checked each arrangement and loaded its cues through the deck path. Both reply orders produced the same saved sections, cues and audit flags. The arrangement-first test retained all 80 replies that arrived before their rhythm results. It also recovered from 18 simulated reply failures for the 99 recordings.

The older R1172 fixture has 39 simulated registrations alongside the same 99 recording identities. Both reply orders passed for all 138 recordings. The arrangement-first test recovered from 21 simulated reply failures. The full fixture had 119 recordings with no audit flags. The three crate counts with no flags were 49, 60 and 22.

The transfer has no audio file with a file digest that equals a saved analysis digest for those 138 recordings. A decoded copy could have a different file digest. The replay verifies the saved preparation and its deck cues. Actual offline Music playback and iPad registration still need separate checks.

## Correct the larger audit

R1425 reported the baseline waveform count for FNAF 00 Floor Run. The expanded transfer has full waveforms for all 52 matching recordings. The in-memory cue audit also reused an empty cue list before the app normally fills it. With the production cue allocator, the 6,036-recording audit finds 1,868 actionable cue sets, up from 1,829. [The R1425 tables](r1425-original-pool-audit.md) now give both corrected counts.

`TestBuilds/r1426` holds the transfer checks, reply-order logs and private exceptions by title. The checks reused the verified R1424 Release test bundle. The application and test sources match the current checkout.
