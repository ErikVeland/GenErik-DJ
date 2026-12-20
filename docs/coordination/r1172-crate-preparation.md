# R1172 · Check the eight remaining preparation flags

All eight [crate recordings with a preparation flag](r1171-pool-readback.md) already had deep rhythm. Each had an earlier bar analysis or none at all. Two also had a waveform-only import. The library matching pass considered their existing grids and keys sufficient. The deck preparation check still requested a bar analysis.

The Mac used private copies of the eight exact CAF files and the current base analysis settings. It preserved the deep results, Traktor records and corrected keys. The first check rejected changes to three grids with the manual flag. All three came from unlocked Traktor entries. The app permits an automatic update when the existing grid still matches the unlocked import. A fourth grid also changed.

## Retain the earlier timing

The conservative replay used the refreshed results for I Got No Time, Jackie's Box, Sandstorm (Radio Edit) and NOW'S YOUR CHANCE TO BE A. Each kept its grid, key and preparation. The other four retained their earlier records.

| Earlier timing retained | Saved BPM | Trial BPM | Saved anchor frame | Trial anchor frame |
| --- | ---: | ---: | ---: | ---: |
| Mr. Brightside | 73.982 | 147.956 | 125788.194 | 760.923 |
| Pretty Rave Girl | 87.480 | 175.000 | 221.000 | 464.542 |
| Five Nights at Freddy's | 103.005 | 103.003 | 4686.992 | 4434.398 |
| It's Been So Long | 96.004 | 96.002 | 110224.863 | 110163.182 |

The tempo doubled on the first two. The other two moved the anchor by about 5.7 and 1.4 ms. A clear audit cannot establish the better musical timing. No live grids changed.

## Stored results

Both private libraries reopened with 138 rhythm records, complete waveforms, version 8 arrangements and suggested cues. The replay that accepted all changes cleared 123 entries. The conservative replay cleared 119, up from 115.

| Mac test group | No flags | Key missing | Grid missing | Preparation pending |
| --- | ---: | ---: | ---: | ---: |
| 99 earlier registrations | 83 | 11 | 1 | 4 |
| 39 simulated registrations | 36 | 3 | 0 | 0 |

The conservative replay cleared 49 of 59 H&D Floor Run entries and 60 of 68 FNAF Floor Run entries. It cleared 22 of 25 Priority Requests. These groups overlap. My Ordinary Life still lacks a resolved grid. Keep the four timing choices open for musical review. Verify the current iPad identities and preparation after the hold.

The private helper used the R1166 optimised core object and the source at `7dc2651a3` for the storage test. See `TestBuilds/r1172` for the source records, signatures, `refresh.log`, `Stable.log`, `Trial.log`, `Timing comparison.csv` and `Crate exceptions.csv`. The Mac retained both test libraries. This check changed no app policy or pool records.
