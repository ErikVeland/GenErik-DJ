# R1648 · Check the transfer for audio under alternate paths

[R1425](r1425-original-pool-audit.md) verified that the transfer contains the original media for seven of the 911 pairs in [R1233](r1233-source-check.md). This audit checks whether the other audio files in the transfer can reproduce any of the remaining identities.

The audit verifies the transfer manifest and both target identities for each of the 911 pairs. It reads every transferred file in the Audio folder through the existing file reader and the Music export path. The Music export uses private scratch storage. Both paths compare the complete file digest, sample rate, frame count and channel count.

The two unresolved saved recordings are included as separate targets. The audit also compares the 95 previously verified CAF receipts. Their recorded file locations are unavailable on this Mac, so those rows describe earlier evidence.

The 14 retained boundary-recovery files from [R1238](r1238-mp3-boundaries.md) match their recorded digests. Those files verify both identities for each of the seven available originals.

## Decoder results

All 142 files completed both the library file read and the Music export. The sample rate and channel count agreed for every file.

| Format | Files | Frame count changed | Opening changed |
| --- | ---: | ---: | ---: |
| MP3 | 85 | 60 | 0 |
| M4A | 56 | 0 | 16 |
| AIFF | 1 | 0 | 0 |

The Music export added 529 frames on 36 MP3s and removed 623 on 15. The largest difference was 10,418 extra frames on two 44.1 kHz MP3s, about 236 ms. These counts measure the reader difference on the same input file.

The Music export matched six target identities from the 911 pairs. All six came from their original transferred paths. The full audio scan also matched 11 recordings in the saved workspace. All 11 already had waveform cache files.

## Remaining sources

All 904 pairs with an absent original still need source audio. The transfer supplies no exact alternate file for either side of those pairs. Neither unresolved recording matched a full identity or an opening across all 142 files.

The duration check added one AIFF candidate for the second unresolved recording. It had the same sample rate and channel count and 378 extra frames. The saved opening matched none of the 379 possible start positions for an interval of the required length. Leave the recording unresolved.

`TestBuilds/r1648/remaining-source-pairs.json` lists the original paths, Music IDs and both verified target identities. `unresolved-recordings.json` records the two saved Music entries and their expected identities. The directory also holds the input checks, reader and comparison results.

The audit ran on the Mac with network access denied. Live pool adoption, offline playback of the missing recordings and physical A10X acceptance remain open.
