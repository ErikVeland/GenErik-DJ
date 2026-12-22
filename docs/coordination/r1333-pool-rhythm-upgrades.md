# R1333 Upgrade older saved rhythm from the catalogue

The shared catalogue requested a rhythm reply only when the recording had no saved result. Its library write used the same test. A recording with an older result therefore missed an upgrade that the local analysis policy already allowed.

The catalogue uses the existing profile upgrade policy when it selects a request and again when it saves a reply. The second check uses the latest library state. It protects a result that arrives locally during lookup. The reader still checks the audio identity and complete frame coverage. The existing adoption rules protect manual grids, corrected keys and performance cues.

## Private replay scope

The replay uses the 152 exact rhythm replies and saved registrations from the private R1235 transfer. The checked workspace archives supplied generation 14 results or missing results. The test copy gives 13 recordings an older profile and 13 recordings a current result. The other 126 start without rhythm. The replies use the unmodified archived payloads.

| Rhythm result after reopening | Baseline | Fixed reader |
| --- | ---: | ---: |
| Filled a missing result | 126 | 126 |
| Upgraded an older result | 0 | 13 |
| Kept an older result | 13 | 0 |
| Kept a current result | 13 | 13 |

Both fixed runs reopened 152 current rhythm results with exact audio identity and full frame coverage. One run retried 17 simulated record failures. The ordinary scan took 31 bounded pages, compared with 28 on the baseline. The extra pages include the upgrade requests.

Both runs also reopened 143 saved grids, 138 selected keys and 80 full waveforms. They reopened 152 usable arrangements with 1,838 sections, 1,156 suggested cues and an actionable cue for each recording. Seventy-two arrangements used the version 6 migration. The upgrade changed the rhythm result count. The other coverage counts agreed with the baseline.

## Focused checks

The new catalogue test failed on the baseline and passed with the fix. It checks that the reader requests older results, skips a current result and preserves the current evidence that arrives during a lookup. It also checks the locked grid, corrected key and manual cue. The 25 focused tests passed. The separate damaged-waveform replay again deferred the replacement, repaired the waveform and reopened all 152 arrangements.

`TestBuilds/r1333` holds the test source, prepared fixture recipe, input digests and logs for both versions. These checks use local saved replies. Live catalogue coverage, offline Music playback and iPad adoption require separate verification.
