# R1112 · Music analysis on the A10X, 19 December 2026

Finder finished the second Music sync at 16:19:09 Brisbane time. The 411 diagnostic read the native catalog and saved workspace from 16:40:52 to 16:42:19. It ran without deck playback. The diagnostic checked the saved preparation. It did not replace grids or import results.

## What the iPad had

Music listed 7,208 local entries. Of these, 6,088 had a saved match and 1,120 did not. The workspace held 6,036 tracks. Multiple Music entries can share a saved track.

Of the 6,088 matches, 4,514 had deep analysis that the app accepts. The other 1,574 lacked deep analysis. A separate check found 5,988 matches without both a current arrangement and automatic cue data. A total of 5,981 lacked a usable saved cue or loop in the checked slots. These groups overlap.

The audit checked each registered waveform through the app reader. It checked frame coverage, grid, key, preparation status, deep profile, structure version and cue bounds. It flagged duration differences of at least two seconds. Only one Music entry had no flags. This strict check includes preparation upgrades. An entry can have useful analysis and still need an upgrade. The audit did not verify musical accuracy by ear.

| Crate | Entries | Registered | Current deep | Missing deep among registered | No registration |
| --- | ---: | ---: | ---: | ---: | ---: |
| H&D 00 Floor Run | 59 | 47 | 1 | 46 | 12 |
| FNAF 00 Floor Run | 68 | 52 | 18 | 34 | 16 |
| FNAF Priority Requests | 25 | 10 | 6 | 4 | 15 |

All 138 distinct crate tracks decoded their openings. The 152 playlist entries overlap. All 80 registered crate tracks without deep analysis had a first-pass small0 grid configuration. None of the 99 registered tracks passed the combined arrangement and cue check. The 411 diagnostic marked these 99 as different audio. A check of the matching library snapshot showed that all 99 lacked a saved playback identity and fingerprint. The evidence cannot establish an audio mismatch. Commit 9af576f3 separates the two cases.

## Mac and cloud comparison

The full Mac manifest had 92,770 entries. Mac receipts confirmed 98,320 revisions on 18 December. Revisions can include more than one update to a track. The iPad campaign had 6,087 Music IDs and reported 4,538 completed and 1,549 errors. Only eight of the current 138 crate IDs appeared in that campaign.

Of the 1,574 entries without deep analysis, 1,067 had an earlier source identity mismatch, one had an ambiguous identity, one failed decoding and 505 had no error record. The iPad delivery log also showed repeated 45-second timeouts. These timeouts do not identify which tracks failed delivery.

The comparison checked 4,989 iPad and 92,672 full campaign records against confirmed revision IDs. It required an automatic generation 14 result with matching audio hash, sample rate, channel count and frame count. Only two missing entries matched. Neither belonged to these crates. Unregistered items need an audio identity before this check. Other pool records and alternate encodings remain unverified.

The local reports in `TestBuilds/r1111/audit411/` contain private library data. See `Gig-crates.csv`, `All-Music.csv`, `delivery-check.csv`, `match.log` and the raw JSON reports. The comparison used the campaign records in `/Volumes/iTunes/GenErik DJ Analysis/r156`.
