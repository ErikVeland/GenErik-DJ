# R1163 · MP3 copies in the Mac analysis archive

The [previous search](r1156-crate-candidates.md) left 143 Music entries with incomplete Mac records. The saved iPad catalogue had no audio identity for these entries. The Mac archive listed some alternate paths for a recording. Only one path supplied the analysis. Each other file needed a separate check.

## Exact audio checks

Of the 143 entries, 19 had no usable archive and 15 had several archived identities. The other 109 referred to 225 files. The check verified the archive digest and the current rhythm profile. It also checked the contribution through the app reader. A full decode matched 208 files. The same reader rejected 17.

The 28 MP3s formed 14 pairs. The compressed packets matched within each pair. Thirteen pairs had a packet table on only one copy. Its priming interval was 528 frames. The standard reader sometimes stopped early on the copy without a table. The audio packet reader reproduced all 13 complete recordings after that interval.

On a tagged copy of “Bucky Done Gun”, the reader sometimes returned 529 extra frames. Removing them from the end reproduced the complete saved recording. Skipping the first 528 frames on this copy failed.

## Recovery limits

The new Mac checks run only after a normal read misses a saved identity. Both require stereo audio at 44.1 kHz.

- For a file without a packet table, each packet must contain 1,152 frames. The excess must be between 528 and 4,608 frames and include part of a packet. Try a start at frame 528. Keep the existing limits for whole packets.
- For a standard read with exactly 529 extra frames, try the saved interval from frame zero.

The sample rate, channel count, frame count and complete hash must all match. The app discards an unsuccessful candidate. The live playback decoder did not change.

## Results

The 13 untagged copies failed the first test. They all passed after the change. All 31 earlier MP3 cases passed in the same run. The focused checks covered shifted audio, incorrect hashes, packet limits and the unchanged 48 kHz rule. This run skipped the separate long AAC fixture.

The Mac repeated all 28 MP3 checks and seven M4A checks. Combined with the unchanged M4A results, 222 of 225 files matched. All copies agreed for 107 entries, up from 94. These 107 entries represent 105 distinct archived identities.

Three files had the expected frame count and different hashes. Only three of four copies of “Give Me The Night” matched. Two of four copies of “The Gifted Girl” matched. Both entries remain unresolved.

| Evidence for entries without a saved iPad identity | Entries |
| --- | ---: |
| Earlier Mac candidates | 873 |
| New Mac candidates with all copies verified | 107 |
| Different archived identities | 119 |
| Conflicting decodes | 2 |
| No usable archive | 19 |
| Total | 1,120 |

Of the 1,120 entries, 980 have Mac candidates. Of these, 974 had a duration within two seconds of the saved catalogue. Six still need a duration check. The 873 earlier candidates retain their [previous evidence](r1156-crate-candidates.md). This pass did not repeat those checks.

The [saved playlist replay](r1153-saved-aac.md) still applied 1,522 rhythm records. It found 1,728 arrangements with usable suggestions. The wider local replay returned 1,523 and 1,774. These counts overlap. No pool publication, preference change or device transfer occurred in this pass.

After the hold, confirm the current device audio identities before applying any candidate. Check the waveform, grid, key, sections and cue slots separately. Preserve manual corrections.

## Private evidence

The local folder is `TestBuilds/r1163`. The initial reader used `f3eacb563` with the R1162 patch. The patch matched the source at `31ec2e6fa`. The new checks used that revision with `changed.patch`.

See `coverage.log`, `Check2.sha`, `batch.log`, `proofs`, `misses-final.log`, `packets.txt`, `alignment.log`, `interval-repeat.log` and `raw.log`. The test records are in `before.log`, `changed.log`, `combined.log`, `Updated.sha`, `after.log`, `after/proofs`, `pool0.log` and `pool1.log`. See `reconcile.log`, `local-evidence.json` and `Local candidate checks.csv` for each outcome.
