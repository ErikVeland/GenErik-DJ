# R1262 · Verify archived arrangement caches

The frozen [R628 plan](shared-arrangements-r628.md) includes saved arrangement caches for 236 audio identities. Seventy matched a recording that still lacked usable sections after the [R1256 offline replay](r1256-offline-preparation-coverage.md). The plan held 71 cache copies for those 70 recordings.

The Mac checked both plan files and the original pool archive against the private transfer digests. For each candidate, it matched the record key and the complete decoded audio identity in the original archive to the saved recording. It checked the audio digest, frame count, sample rate and channel count, and verified the archive's generation 14 rhythm coverage. A title and genre comparison checked the cache's section context after the audio identity had matched.

The cache also had to match the receiving recording's saved analysis configuration and rhythm profile. The Mac sent compatible version 6 sections through the app's existing local migration and catalogue reader. The app aligned the sections to the saved deck grid and calculated its cue slots from the sections. The replay used only temporary files and supplied no archived cue slots to the reader.

The first test required the saved sections to match the analysis configuration in both the rhythm archive and the receiving library. It restored one arrangement. When the test used the rhythm archive to prove audio identity and the saved library to check the arrangement configuration, it restored 47.

Ten other caches had two unlocked fragments with one section ID. Each pair enclosed a single inserted section. The original fragments differed only in their frame boundaries. This matches the historical [split bug fixed in R1123](r1123-verified-sections.md). The private replay assigns a fresh ID to the later fragment and checks the result through the same catalogue validator. The ranges, labels, confidence values and landmarks remain part of the validated arrangement.

## Reopened workspace

Fifty-eight recordings passed validation after the ID repair. The catalogue reader restored 57 in 633 pages. It left one valid result outside the saved downloads. Six cache copies differed from the receiving analysis configuration and seven lacked sufficient structural evidence. One candidate had two cache copies.

| Check across 6,036 recordings | R1256 copy | After R1262 |
| --- | ---: | ---: |
| Usable arrangement | 1,839 | 1,896 |
| Actionable cue in the deck's eight slots | 1,851 | 1,908 |
| Usable arrangement and actionable cue | 1,839 | 1,896 |
| Full saved waveform | 100 | 100 |

The final copy differs in 57 arrangement files. The earlier 47 restores produced the same saved values in the final run. The library metadata and waveform files matched byte for byte. The saved performance settings and manual cue values also matched. All three priority crates kept their earlier coverage counts.

## Evidence

The private replay and five cue audit cases passed. The standard focused checks also passed without private fixtures. `TestBuilds/r1262` holds the candidate and source digests, private replay code, earlier runs, final workspace and recording-level audit. The workspaces are disposable copies. Offline Music decoding, current service contents and device adoption remain open. The iPad and delivery holds continue.
