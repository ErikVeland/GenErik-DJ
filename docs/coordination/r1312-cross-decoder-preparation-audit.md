# R1312 · Verify saved preparation across decoders

The Mac audit used 12 real pairs from the [pool audio comparison](r1268-paired-pool-identities.md) and [earlier MP3 comparison](r1238-mp3-boundaries.md). It verified the saved analysis records and decoded CAF files against their original checksums and audio identities. It used the established decoder offsets to compare all available overlapping PCM frames. The checks ran on disposable workspace copies at `eb9b6fd02cb7`.

## Decoded audio and beat timing

Ten of the 11 MP3 pairs matched across their entire aligned overlap. Six also had only silence outside the overlap. The other MP3 pair differed at two frames near the tail. Across the 11 pairs, 133,791,131 overlapping stereo frames matched. The Mac CAF for the AAC pair passed the identity check. The original iPad CAF for that pair is still missing.

Four pairs had equal frame counts. All 12 pairs had equal rhythm window counts and the same learned key label. The largest learned key score difference was 0.01912. The audit compared proposals within the verified shared span after applying the PCM offset.

| Proposal | Largest disagreement | Points in that pair | Case |
| --- | ---: | ---: | --- |
| Fixed downbeats | 7.46 ms | 118 bars | `pool-3` |
| Adaptive downbeats | 13.93 ms | 80 bars | `pool-5` |
| Guided phase | 0.35 ms | 640 beats | `earlier-1` |

The adaptive case had identical PCM throughout the overlap and only silence outside it. Another pair had identical fixed downbeats over 110 bars and 529 extra silent frames at the tail. The exact identity check still rejected a cross-identity copy. The guided-phase pair had equal lengths but needed a 576-frame offset. These measurements describe differences between saved proposals. Musical accuracy needs separate review.

## Offline recovery and validation

| Check | Result |
| --- | --- |
| Exact archived rhythm records | Accepted, saved and reopened all 24 with the existing catalogue validator and library service. |
| Rhythm records tried on the paired identity | Rejected all 24 and kept the workspace revision. |
| Waveforms from exact decoded audio | Rebuilt, saved and reopened 23 waveforms with 619,744 bins. |
| Waveforms tried with the paired CAF | Rejected all 23 attempts. |
| Manual preparation | Kept locked grids, corrected keys and key decisions. Saved cue and loop files stayed byte for byte the same. |

Use the archived result when the target audio identity and complete frame coverage match. Rebuild missing waveform data from the verified target audio. Compare translated grid proposals during review if the overlapping audio has been verified. Keep missing target results unresolved until the corresponding audio or analysis is available.

The AAC payload for the original iPad identity passed archive validation. Its decoded source and waveform remain unverified. The audit checked preservation of existing cues and loops. Recovery of arrangements and new performance cues still needs its own check. The results cover offline validation, adoption and waveform recovery. [R1256](r1256-offline-preparation-coverage.md) covers local catalogue traversal. The gig iPad and cloud were outside this audit.

`TestBuilds/r1312` holds the private input manifest, verifier commands and source, results by pair, reopened workspaces and validation logs.
