# R1238 · Recover both archived identities for seven MP3s

The second Mac completed the [interrupted R1233 check](r1233-source-check.md). It used the seven source files from the verified private transfer and rebuilt the offline helper against local TDJCore. The original plan and saved replay supplied 14 target identities.

Each MP3 reproduced both of its target identities. Every result matched the full file digest, frame count, sample rate and channel count. The normal decode, exact interval recovery and packet recovery provided the matches.

## Compare the verified PCM

The tool compared float samples across both channels. It found the alignment at three locations and then checked every frame in the overlap. All seven overlaps matched bit for bit. The two archived versions of each recording had the same sample rate and channel count.

| R1233 case | Sample rate | Old minus new frames | Exact common frames | Extra at old start | Extra at old end | Extra at new end |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 48,000 | 0 | 12,993,984 | 576 | 0 | 576 |
| 2 | 44,100 | 0 | 15,906,769 | 576 | 0 | 576 |
| 3 | 44,100 | 0 | 41,065,920 | 576 | 0 | 576 |
| 4 | 44,100 | −768 | 5,240,785 | 576 | 0 | 1,344 |
| 5 | 44,100 | 529 | 9,695,232 | 0 | 529 | 0 |
| 6 | 44,100 | −384 | 11,275,489 | 528 | 0 | 912 |
| 7 | 44,100 | −1,152 | 5,031,360 | 576 | 0 | 1,728 |

In six cases, the old result retained leading frames equal to the MP3 packet table's priming count. The new result retained trailing frames equal to the table's padding count in all six.

The case 1 new tail and the case 2 old start contain non-zero samples. Case 5 has no readable packet table. Its old version retained 529 silent frames at the end, and the common audio starts at the same frame in both versions.

Case 4 also changed between two normal decodes of the unchanged MP3. The second raw decode had 529 fewer frames. Both packet recoveries still reproduced the same saved digest. This is a separate observation from the 768-frame difference between its archived results.

## What the comparison establishes

Decoder boundaries explain the seven tested differences, including the three pairs with equal lengths. A same-length match can still move the beat grid against the audio by 576 frames. Keep the existing identity check. Use verified recovery of the required interval before reusing a result. Keep manual preparation and timing checks in the adoption path.

The results apply to these seven MP3s. The other R1233 pairs, the two unresolved recordings, current service coverage and device adoption still need separate checks. This work used local copies and fixtures.

`TestBuilds/r1237` holds the first exact-recovery logs and local helper digests. `TestBuilds/r1238` holds the repeated decode checks, proof files and `pcm-comparison.log`. The PCM copies stay in the private work directory. The first local attempt stopped because Foundation normalised the scratch path from `/private/tmp` to `/tmp`. The revised helper resolves both the allowed and supplied paths before comparison.
