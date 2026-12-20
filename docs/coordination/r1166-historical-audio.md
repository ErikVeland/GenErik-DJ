# R1166 · Historical Music recordings and the analysis pool

## Matching the same recording

The [saved build 411 audit](r1153-saved-aac.md) left 1,120 Music entries without a registered audio identity. The Mac retained an earlier Music inventory and libraries from builds 220, 222 and 224. All three builds agreed on the identities of 48 of these entries. The source IDs and titles matched the later catalogue. Durations agreed within two seconds. One artist name had extra space.

Only one of 33 [earlier Mac candidates](r1163-mp3-copies.md) for these 48 entries matched its historical audio identity. The other 32 matched different audio. A title, a duration or agreement between several Mac copies cannot establish which interval Music exported.

| Evidence for the 1,120 entries | Count |
| --- | ---: |
| Verified Mac recording and result for an older iPad identity | 48 |
| Mac candidate without an earlier identity | 947 |
| Several archived identities | 117 |
| Conflicting Mac decodes | 2 |
| No usable archive | 6 |

The 48 include 13 previously missing entries and two with several possible identities. Their current device identities remain unknown.

## MP3 endings

The Mac reader rejected three test intervals before this change. All three matched after the change. The private decode retained the original start.

| Recording | Saved frames | Extra decoded frames |
| --- | ---: | ---: |
| Big Mix Out | 33,095,680 | 2,432 or 2,961 |
| Kiss the Sexy Back | 12,648,448 | 512 |
| Mojaita 2022 | 9,859,072 | 273 |

The saved lengths were multiples of 4,096 frames. For these stereo 44.1 kHz recordings, the Mac can try an ending up to four MP3 packets earlier. The decoded length must end on a 1,152-frame packet boundary or 529 frames later.

One packet read of “Mojaita” ended 256 frames early. All 16 standard reads returned 273 extra frames. The last 1,024 frames were silent. Four private copies ending at the shorter packet boundary failed before the change and passed afterwards.

The short read must end on a packet boundary exactly 256 frames before the saved block end. Both channels must contain silence for the preceding 529 frames. Every candidate must reproduce the complete file hash, sample rate, channel count and frame count. A mismatch leaves the input unchanged. The live decoder did not change.

## Private results

The original [93,624-record plan](r1113-shared-analysis.md) included 32 of the 48 exact keys. The current catalogue reader accepted all 32 local archives. The other 16 keys were absent from the plan. This comparison used saved files without querying the public pool.

The earlier inventory supplied 29 exact archives. A local run prepared 19 more from verified audio. Three of those 19 overlap the original plan. The current reader accepted all 48 against the historical track records.

| Check on the 48 recordings | Passed |
| --- | ---: |
| Current deep rhythm across all frames | 48 |
| Beat grid | 48 |
| Complete waveform after save and reload | 48 |
| Accepted musical key | 44 |
| Verified version 6 arrangement with usable cue suggestions | 12 |

The waveform check covered 6,460,856 bins. The four long mixes accounted for 3,882,918 bins. Four tracks lacked accepted keys.

- Babes Beat 4
- Babes Beat 5
- Lost Bam Bam (Sister Nancy x Lauryn Hill)
- Retro Party

The 12 arrangement files matched their saved publication receipts. The reader generated suggestions for empty slots. This check did not verify version 8 arrangements or installed cue positions. The other 36 arrangements remain unverified.

## Verification

Thirteen focused tests passed, including all 44 earlier MP3 fixtures. This run skipped the separate long AAC fixture. The saved playlist replay applied 1,522 rhythm records and 1,728 arrangements with cue suggestions across 851 pages. The separate wider replay applied 1,523 and 1,774 across 865 pages. These counts overlap.

The private files in `TestBuilds/r1166` include `Historical audio checks.csv`, `Local candidate checks.csv`, `history.log`, `DirectBefore.log`, `DirectAfter.log`, both `bound-*.log` files, `changed.log`, `Full.log`, `seed.log`, `full-read.json` and both pool logs. The source was `8af03aa28` with the saved patches. The four long analyses used the existing offline runner from `057475342a` after checksum verification.

The first retry started before the Mac tool had a signature. It produced no archive. The signed retry succeeded. The Mac retained the source recordings, reports and archives. It released four temporary decoded copies after verification.

No upload or device transfer occurred in this pass. After the hold, compare current audio identities before adoption. Check local corrections, arrangement versions, cue positions and offline playback separately.
