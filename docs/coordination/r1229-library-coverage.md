# R1229 · Account for cached and unlisted pool results

## Reproduce the incorrect count

The Mac replay combined the [saved build 411 inventory](r1153-saved-aac.md) with 1,523 private rhythm replies. The load replay had the same 6,036 recording identities. It already had the deep result for the 64-minute mix “22: GenErik in the Open Air II”.

The reader skipped that reply. The old test expected the reader to apply all 1,523. It failed with 1,522. The playlist test had no equivalent check.

The revised test checks the track IDs and recording keys for every eligible adoption in either scope. It validates the audio and full frame coverage for cached and out-of-scope replies separately. An unknown recording fails the test. The change affects the Mac replay only.

## Compare the two libraries

| Saved library | Scope | Applied | Already present | Outside scope | Still need bar analysis after adoption |
| --- | --- | ---: | ---: | ---: | ---: |
| Build 411 | Playlists | 1,522 | 0 | 1 | 1,008 |
| Build 411 | All downloads | 1,523 | 0 | 0 | 1,009 |
| Load replay | Playlists | 1,521 | 1 | 1 | 1,007 |
| Load replay | All downloads | 1,522 | 1 | 0 | 1,008 |

Windowlicker accounts for the extra download in both libraries. All four replays used the same replies and left the download preference unchanged. Only 377 new matches in each replay had a grid, a key and no outstanding preparation request. Waveforms, sections and usable cues need separate checks.

The original 93,624-record plan had 4,495 exact matches in these 6,036 recordings. The load replay also had 4,495 embedded results. They shared 4,493 identities. No Secrets and Die For You were in the plan and needed replies. The mix and Hopes and Dreams had embedded results outside the plan.

The build 411 copy had 4,494 embedded results. The 1,523 private replies brought coverage to 6,017 distinct recordings. The load replay reached the same count after removing the duplicate mix. These are generation 14 rhythm results with full frame coverage. This count describes the local files.

## Separate the remaining 19 recordings

Two recordings in the Music catalogue still lacked matching Mac source files. They are LOW BUDGET VAGINA by Te$Fu and LOW BUDGET VAGINA, AMANDA by Karen & Dj Brownin.

The other 17 had earlier registrations. No Music entry in the saved catalogue used those source IDs. The Mac manifests yielded 42 candidate path and recording pairs. The earlier analysis results for these paths had no matching audio hash. Check each decode against the earlier registration before preparing a private result.

The [19 crate flags](r1201-effective-cues.md) concern key confidence, grid and preparation. They are a separate group. The crate replay accepted all 80 new rhythm replies and found sections for all 138 recordings.

## Checks and evidence

Both scopes passed with both libraries. The two-entry fixture applied one reply to both tracks. The 48 historical and 152 combined recordings each received their expected replies. Those tests count section suggestions. Use the separate [deck audit](r1201-effective-cues.md) for installed slots.

Three deliberate errors failed. The reader rejected a different recording under the key of a cached track. It also rejected the wrong audio for an eligible track. The audit rejected a reply with no registration.

The private evidence in `TestBuilds/r1229` uses 75bece798 and the patch beside each log. See `check.txt`, `archive.txt`, `before.log`, `revised.log`, `cachedPlaylists.log`, `originalDownloads.log` and `originalPlaylists.log`. The extra checks are in `linked.log`, `crates.log`, `historical.log`, `combined.log`, `unknown.log`, `wrongEligible.log` and `wrongCached.log`.

Verify the current iPad registrations, actual service replies and saved results after the hold. The tests used local copies only.
