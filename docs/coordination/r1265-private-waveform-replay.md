# R1265 · Rebuild waveforms from the private transfer

The R1235 transfer contains 224 waveform cache copies under 144 distinct names. The [R1262 workspace](r1262-archived-arrangement-cache.md) already had every cache that matched a saved waveform reference.

The Mac checked local source files for 36 recordings with missing waveforms. Seven had verified PCM from [R1238](r1238-mp3-boundaries.md). Twelve had a local file in the original pool plan. Seventeen had a saved decode proof from [R1229](r1229-library-coverage.md). These last 17 were earlier registrations outside the saved Music catalogue.

The test checked the decoded file digest, sample rate, channel count and frame count against the saved analysis. The app rebuilt each waveform and reopened the saved cache with its production reader. Each rebuilt waveform had the expected number of bins through the end of the recording.

| Source | Checked | Rebuilt and reopened |
| --- | ---: | ---: |
| Verified PCM | 7 | 7 |
| Original pool plan | 12 | 11 |
| Earlier registrations | 17 | 17 |
| Total | 36 | 35 |

The Mac reopened 135 complete waveforms across 6,036 recordings, up from 100. The rebuilt waveforms cover 745.73 minutes of audio. Seventeen link to saved Music downloads and 18 sit outside those downloads. One recording cleared its last local preparation check, which raised that count from 80 to 81.

The library metadata, saved performance file, 1,896 arrangements and 100 existing waveform files matched byte for byte. Thirteen results also matched an earlier debug run. Four focused waveform tests passed on the Mac.

The remaining AAC file had the expected frame count. Two Apple decode paths produced identical samples. Both output digests differed from the saved file digest, so the test left that waveform missing. The two recordings with unresolved rhythm results are outside this waveform check.

`TestBuilds/r1265` holds the input digests, replay source, run logs, copied workspace and recording audit. A sandboxed run failed to decode the compressed sources. The final Mac run had local access to the audio decoder. Offline Music playback and A10X adoption remain open. The iPad and delivery holds continue.
