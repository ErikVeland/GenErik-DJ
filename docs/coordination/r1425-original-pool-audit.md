# R1425 · Verify the private pool archive and saved library

The Mac checked all 93,624 payloads in the original plan. The current reader accepted every archive and verified full generation 14 rhythm coverage for its exact audio identity.

The saved library replay verified valid rhythm for 6,034 of 6,036 recordings. Earlier test fixtures supplied 99 additional full waveforms. The replay opened 100 waveforms and resolved 1,856 arrangements in total.

## Original plan

Both plan files account for all 93,624 ZIP members. Each member matched the digest in its filename and the audio identity in its plan entry. The validator checked the archived sample rate, frame count, channel count and audio digest. It also checked the rhythm window count and full frame coverage.

| Data in the local ZIP | Payloads |
| --- | ---: |
| Valid current rhythm result | 93,624 |
| Grid available | 62,652 |
| Grid available with no automatic bar analysis pending | 62,625 |
| Selected key available | 79,750 |
| Full waveform | 0 |
| Arrangement | 0 |
| Actionable cue | 0 |

The plan covers 4,495 saved recording identities. Of these, 4,493 already had current rhythm in the saved library. The app flags 76,497 results in the original ZIP for rhythm review. The ZIP contains source analysis for the historical campaign. Arrangement replies came from the separate saved catalogue files.

## Saved library replay

The catalogue has 7,208 entries. The saved library resolves 6,088 to 5,973 of its 6,036 recordings. It has no registration for the other 1,120 entries. The saved catalogue marks all its entries available.

| Preparation measure | R1177 snapshot | After local replay |
| --- | ---: | ---: |
| Valid current rhythm | 4,495 | 6,034 |
| Grid available | 5,941 | 5,941 |
| Grid available with no automatic bar analysis pending | 628 | 628 |
| Selected key available | 5,895 | 5,903 |
| Full waveform reopened | 1 | 100 |
| Usable arrangement | 1 | 1,856 |
| Actionable cue | 0 saved | 1,868 after cue calculation |

All 1,540 separate rhythm replies passed exact identity and coverage checks. One duplicated an embedded result. The adoption rules changed one automatic grid and preserved the protected grids and corrected keys. The two gaps identified in [R1230](r1230-unlisted-audio.md) remain open.

The current resolver used 99 version 8 replies and migrated 1,756 version 6 replies. The existing local cache adds one arrangement. The arrangements contain 22,060 sections. The cue calculation found an actionable cue for 17 recordings before section cues ran and for 1,868 afterwards.

[R1426](r1426-priority-crate-replay.md) reran the cue audit with the same allocator the app uses when it saves a reply. It also checked crate totals against the expanded set of waveform files. The tables include those corrections.

The test matched waveform filenames to saved references and checked the transfer digests. The current reader reopened and verified all 100 distinct cache files. Eighty recordings had all measured preparation components with no automatic bar analysis pending. Musical accuracy and offline playback still need separate checks.

## Priority crates

The counts use the saved catalogue entries. An entry can lack several components.

| Crate | Entries | Registered | Full waveform | Usable arrangement | Actionable cue |
| --- | ---: | ---: | ---: | ---: | ---: |
| H&D 00 Floor Run | 59 | 47 | 47 | 47 | 47 |
| FNAF 00 Floor Run | 68 | 52 | 52 | 52 | 52 |
| FNAF Priority Requests | 25 | 10 | 10 | 10 | 10 |

All registered entries in the three crates have a valid current rhythm result after replay. One registered entry in FNAF 00 Floor Run lacks a grid. Across the three crates, 11 registered entries lack a selected key.

## Source files and verification scope

The transfer includes seven of the 911 source files in the [R1233 comparison](r1233-source-check.md). All seven match the transfer manifest. [R1238](r1238-mp3-boundaries.md) reproduced both archived identities for those seven MP3s. The other 904 source files are absent from the transfer.

The audit streamed the ZIP, loaded the saved files through local readers and applied replies in memory. Current service coverage, actual offline playback, iPad adoption and A10X performance remain open.

`TestBuilds/r1425` holds the source commit, helper and input digests, stage counts and private exceptions by title. It also holds the waveform sources and crate counts. The audit used the TDJCore binary for the unchanged source at `ed2ab835`.
