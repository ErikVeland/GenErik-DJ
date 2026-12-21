# R1230 · Recover 17 unlisted recordings from local audio

The [saved library comparison](r1229-library-coverage.md) found 17 registrations outside the saved Music catalogue. The Mac recovered all 17 from existing music files. All new results remain private.

The Mac now has full deep rhythm coverage for 6,034 of 6,036 recording identities in the saved library. The two missing recordings are LOW BUDGET VAGINA by Te$Fu and LOW BUDGET VAGINA, AMANDA by Karen & Dj Brownin. The local inventory search found no source for either recording.

This count covers the embedded results and separate private replies. It excludes the 1,120 Music entries that had no registered identity in the [earlier audit](r1153-saved-aac.md). It cannot establish what the service or the current iPad holds.

## Verify the decoded music

The Mac checked 20 combinations of a registration and a source file. It stopped at the first exact match for each recording. The audio digest, sample rate, channel count and frame count had to match. Sixteen matches used the MP3 packet reader. One used the standard decoder.

The first candidate for Bucky Done Gun was 1,644 frames short. The second matched directly. The two versions of U DJ Adam Madd Bro used different files. They had 157,808,497 and 157,809,649 frames. The Mac kept the two results separate.

The [offline analysis runner](r1125-local-recovery.md) used one verified recording at a time. The current reader checked each archive digest and the recording identity. All 17 results passed the generation 14 and full coverage checks. They covered 1,779,125,177 frames across 1,363 windows. The total duration was 11 hours, 12 minutes and 23 seconds.

## Check catalogue scope

The original copy had 6,036 registrations and 7,208 Music entries. The test added the 17 new files to the 1,523 saved replies. A temporary catalogue added one available Music row per recovered recording. The rows used test URLs. The playlists stayed the same. The test did not open the URLs.

| Mac lookup | Replies applied | Outside scope | Bar analysis pending among new matches |
| --- | ---: | ---: | ---: |
| Original downloads | 1,523 | 17 | 1,009 |
| Temporary downloads | 1,540 | 0 | 1,023 |
| Temporary playlists | 1,522 | 18 | 1,008 |

The playlist lookup also excluded Windowlicker. The temporary rows show what the reader can apply if Music supplies those registrations again. No live registration or preference changed.

## Reopen the results

The first storage fixture lacked required library fields. It failed to open. The second retained the schema and adaptive memory of the saved library. It used a temporary playlist with the 17 recordings.

The normal scan and the scan with three simulated reply failures both saved and reopened all 17 results. Both audits reported the same flags. All 17 retained their earlier grids.

- Fourteen still need bar analysis.
- DJ Danny C on the Tech Decks and Discotron (2017 Gold VIP Remake) still need accepted keys. Their learned key scores were 0.128 and 0.194.
- Bucky Done Gun (GenErik Kaplermix) had a key and grid with no outstanding bar request.

The fixture had no waveform or arrangement files. All 17 still had waveform, section and cue flags. Check those files separately. Check the current Music registrations, actual offline playback and saved results on the A10X after the hold.

## Evidence

The identity checks used 75bece798 and the private files in `TestBuilds/r1229`. See `Probe.log`, `Probe.sha` and `proofs`. The app core stayed the same through 3827410fd. The private runner matched the recorded digest for 057475342.

The reader and restart checks used 3827410fd. See `TestBuilds/r1230` for the script hashes, `pilot.log`, `full.log`, `records`, `replies`, `verified-summary.txt`, `verifiedBase.log`, `verifiedAvailable.log` and `verifiedList.log`. The first failure remains in `storageNormal.log`. See `reopenNormal.log`, `reopenRetry.log` and `keys.txt` for the corrected checks.
