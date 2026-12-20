# R1153 · Saved M4A interval and catalogue replay

The [private batch](r1125-local-recovery.md) reached its disk limit before the last recording. The Mac then used the M4A decoder directly with room for two full decodes and a 15 GiB reserve. The recording ran for 13 hours and 14 minutes. The first result failed the saved identity check.

The Mac returned 2,100,232,192 frames. The saved preparation used 2,100,232,128. The complete interval from frame zero through the saved end reproduced the original preparation hash.

The Mac analysis and arrangement tools now try this interval if an M4A decode fails the normal check. The fallback requires 44.1 kHz stereo and exactly 64 extra frames. It checks the full hash, sample rate, frame count and channel count before replacing its private decode. It leaves the source file and the live decoder unchanged.

The real decode passed the new reader in 72.43 seconds, including independent checks of the input and output. The reader rejected 63 and 65 extra frames and a wrong hash. It preserved the rejected inputs. Five MP3 checks and a separate 31-file MP3 replay also passed. The local runner produced a verified generation 14 archive for the recovered interval.

## Saved build 411 library

All 1,360 available recordings passed the private batch checks, including the 11 earlier exceptions. The [earlier archive](r1123-verified-sections.md) supplied 163 more. Several Music IDs can refer to one recording.

| Deep rhythm status | Music entries |
| --- | ---: |
| Present at the audit | 4,514 |
| Missing at the audit, exact private result on the Mac | 1,572 |
| No matching Mac source found | 2 |
| No saved audio identity | 1,120 |
| Total | 7,208 |

The source search found no candidate for “LOW BUDGET VAGINA” by Te$Fu or “LOW BUDGET VAGINA, AMANDA” by Karen & Dj Brownin. Metadata alone cannot establish either audio identity.

| Local lookup | Pages | Rhythm records applied | Arrangements with usable suggested cues |
| --- | ---: | ---: | ---: |
| Playlists | 851 | 1,522 | 1,728 |
| All downloads | 865 | 1,523 | 1,774 |

These results overlap. The wider search still requires [separate consent](r1136-download-scope.md). The replay kept that preference unchanged. The files remain private. Check the current iPad library after the hold. Verify the [three crates](r1123-verified-sections.md#final-crate-replay), offline audio, full waveforms, grids, keys, sections and cue slots separately.

See `TestBuilds/r1153` for the source revision, patch, `first.log` and `mp3.log`. The private folder `TestBuilds/r1125` retains the failed direct decode result, `aac-check/check.log`, `aac-check/prepare.log`, `last-aac.log`, the archive checks, `snap16-source.txt`, `snap16.patch`, both `replay-snap16` logs and `snap16 Music coverage.csv`.
