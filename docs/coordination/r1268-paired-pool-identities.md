# R1268 · Compare original Mac and iPad pool identities

The original pool plan lists 1,627 Music file paths with a Mac archive and an iPad archive. Those paths represent 1,600 distinct pairs and 3,060 archive records. The Mac checked the transfer digests. It verified each paired record against its decoded identity and complete generation 14 rhythm result. [Original pool audit](r1256-offline-preparation-coverage.md)

| Format | Paths | Equal frames | Mac longer | iPad longer | Different sample rate |
| --- | ---: | ---: | ---: | ---: | ---: |
| MP3 | 1,459 | 27 | 209 | 1,222 | 1 |
| M4A | 168 | 73 | 30 | 65 | 0 |

All 100 equal-length pairs had different decoded file digests. One stereo MP3 had two sample rates. The Mac archive used 44.1 kHz and the iPad archive used 48 kHz. These counts describe the original archive pairs. [R1233 comparison of later saved results](r1233-source-check.md)

## Reopen the retained audio

The private transfer supplies four MP3s and one M4A from the paired paths. Local decoding reproduced **nine of the ten** archived identities. All four iPad MP3 identities matched through the packet reader. Three Mac MP3 identities matched through the normal asset reader. The fourth matched when the reader recovered its saved interval.

| MP3 pair, in comparison order | Extra Mac lead | Extra iPad tail | Exact frames in overlap | Differing frames in overlap |
| --- | ---: | ---: | ---: | ---: |
| 1 | 576 | 1,046 | 7,812,345 | 2 |
| 2 | 576 | 1,671 | 7,815,178 | 0 |
| 3 | 528 | 1,645 | 9,147,012 | 0 |
| 4 | 576 | 1,728 | 7,807,057 | 0 |

In each pair the extra Mac lead matched the MP3 priming count. Each extra iPad tail contained only zeros. In pair 1, two frames differed in the final 529 frames of overlap. The Mac copy contained zeros at those frames and the iPad copy contained non-zero samples. The saved identities matched before the sample comparison. [Earlier MP3 boundary checks](r1238-mp3-boundaries.md)

The M4A reproduced the Mac archive exactly. Both archive identities specify 44.1 kHz stereo and 7,813,608 frames. The iPad plan points to an earlier `source.caf` export. The transfer supplies the M4A and both rhythm records. It lacks that exported CAF. The Mac decode cannot verify the saved iPad waveform. [R1265 waveform replay](r1265-private-waveform-replay.md)

## Saved preparation

Two MP3 pairs already have full waveforms for their matching iPad recordings. The other two MP3 pairs are outside the saved workspace. The copied library still has 135 verified waveforms. The earlier iPad CAF or a verified decode of it is still required for the missing waveform.

`TestBuilds/r1268` holds the recording audit, input digests, decode proofs and PCM comparison. The checks used local copies. Device adoption and playback remain open. The iPad hold continues.
