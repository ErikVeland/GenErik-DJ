# R569 Global analysis pool

This change is for iOS 1.1.1. Build 273 does not contain it. Hold App Review until the checks below pass.

## User controls

The Global analysis pool page under Library & Preparation reads the public total before opt-in. It checks again every 30 seconds while the page is open and the decks are idle. A missing or unreadable total appears as unavailable.

Both switches default to off. Use shared analysis looks for exact audio matches in downloaded Music playlists. The existing local analysis path handles misses and service errors. The shared result only fills missing deep analysis. Contribute analysis sends eligible automatic results while the decks are idle. Turning either switch off stops future transfers for that switch. It does not remove earlier submissions or shared results.

A contribution includes a decoded-audio fingerprint and automatic beat and key analysis. It excludes audio files, song and playlist metadata, cue points and manual preparation. CloudKit links the intake record to the contributor's iCloud account. Approved analysis is published under a moderator identity.

## CloudKit setup and maintenance

1. Apply the schema in Development.
2. Create a dedicated moderator role assignment or server-to-server key.
3. Store moderator credentials outside the app and repository.
4. Run the total reconciliation task from one trusted worker.
5. Review each intake result before publication.
6. Publish the reviewed result with the operator command below.

Build the existing `tdj-tool` product for the moderator host. Set `GENERIK_CLOUDKIT_POOL_KEY_ID` and `GENERIK_CLOUDKIT_POOL_PRIVATE_KEY` in the worker's secret store. The second variable contains the private key file path.

```sh
python3 tools/shared_analysis_pool.py --environment development refresh-total
python3 tools/shared_analysis_pool.py --environment development publish-reviewed SUBMISSION_ID --validator PATH_TO_TDJ_TOOL
```

The publisher validates and re-encodes the selected payload. It creates one public record per exact audio identity. A retry leaves the existing result in place. The worker counts distinct published identities and refreshes the public total after publication. It also needs periodic reconciliation to handle delayed indexing, removals and failed updates.

## Checks before release

- Verify the Development permissions with two accounts. Confirm that count lookup works with both switches off. Confirm that ordinary users cannot read another account's submission or write a published result or total.
- Submit automatic analysis from one account. Approve the result as moderator. Check that the total increases once. With lookup enabled on the other account, find the exact audio and reuse its analysis. Check the local fallback and preserved preparation.
- Confirm that playback cancels requests and that opt-out stops future work. Check audio and touch while both decks play on the A10X iPad.
- Set intake abuse limits and a removal process. Review App Store privacy answers and publish the matching notice. The existing private iCloud privacy declaration does not cover moderator access to contributions.
- Deploy the verified schema and count worker to Production. Repeat the cross-account check against the signed release candidate before submitting to App Review.

Apple validated the schema and accepted the Development import. The private preparation schema matched before and after.

The Development server key is registered. The private key is stored outside the repository. The key creator's Development user record has the SharedAnalysisModerator role. CloudKit denied creation before the role assignment. After assignment, the signed worker counted four published records, saved the total and read back four. A create-only retry against an existing analysis returned a conflict and left the record in place.

These checks use the moderator identity. Two ordinary iCloud accounts still need to verify contribution, lookup and permissions. The production schema and worker remain pending.

Build 275 installed on the A10X iPad and Duo. The Duo accepted launch. The iPad needs a manual launch. A generated audio fixture had no intake or published record at baseline. The USB-connected Uvasree iPad is a separate eighth-generation device. Build 275 installed and launched there too. Use that iPad and the Duo for the pre-opt-in count and two-account exchange. Use the 10.5-inch A10X iPad for audio and touch acceptance. [Build record](../testing/builds/275.json).

Build 278 was installed on both test devices. The Duo fetched the live count of four in 0.46 seconds. Uvasree’s iPad opened the app on a mobile hotspot, timed out once, then fetched the live total in 1.67 seconds. The iPad had no downloaded tracks in its saved Music catalogue. Test contribution and reuse after both accounts have the same audio available. [Build record](../testing/builds/278.json).

## First launch and library seed

Erik confirmed shared analysis and launch speed on 6 December 2026. The first 1.5 launch shows the shared track count and separate choices to use and contribute analysis. Both choices start off on a fresh install. Users can change either choice in Library & Preparation.

The Mac validated 97,546 automatic analysis archives from the saved iPad and full-library outboxes. They contain 93,624 unique audio identities and 3,922 duplicates. All archives passed integrity and profile checks. The upload file contains the automatic analysis and audio fingerprints. It excludes source audio, song and playlist details, cue points, manual beatgrids and analysis completion dates. The prepared file, checksum and upload tools are in `TestBuilds/r569/r612-seed`.

Production rejected the Development server key. Erik approved a dedicated Production key and moderator access. CloudKit registered the key. The Production comparison shows three new shared-analysis record types and no changes to the existing private preparation type or its grants. Automatic approval review stopped the schema deployment because the first approval covered the key and moderator role. No seed records were sent. The gig iPad was untouched.
