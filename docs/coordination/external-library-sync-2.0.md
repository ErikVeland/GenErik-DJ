# GenErik DJ 2.0 external library sync

The [2.0 milestone](https://github.com/ErikVeland/GenErik-DJ/milestone/1) and [tracking issue](https://github.com/ErikVeland/GenErik-DJ/issues/21) cover automatic two-way sync between existing GenErik DJ and external DJ libraries. Start with rekordbox. Qualify Traktor and Serato separately. [TDJ1 fidelity](fidelity-1.5.1.md) continues alongside this work.

## Current support

| Library | Verified starting point | First open comparison |
| --- | --- | --- |
| rekordbox | Developer settings review keys, beat grids, Hot Cues, memory cues and loops for linked tracks. They also review order and folder placement for linked playlists. GenErik can apply approved local changes. | Check which fields re-import updates on an already-linked track in a disposable existing collection. Verify how the application exposes subsequent changes. |
| Traktor Pro | Developer Settings can review and apply approved keys, beat grids, cues, loops and playlist order in GenErik DJ. The saved links use a Pro 4 NML version 20 collection. The original Traktor DJ importer reads version 17. | Qualify the same existing entries across write-back and restart with the exact Traktor Pro version. |
| Serato DJ | Serato documents crate exports, a separate library backup and file-based cues. An independent 5.0.0 check found that Serato carried SQLite crate changes into its aggregate on restart. | Compare both SQLite files in an exact-version capture. Qualify crate order, grid modes, cue and loop storage on a disposable library. |

The [rekordbox developer format](https://rekordbox.com/en/support/developer/) defines the first exchange fixture. The [rekordbox 7 manual](https://cdn.rekordbox.com/files/20261125175011/rekordbox7.3.0_manual_EN.pdf#page=46) documents playlist import. An XML file round trip alone cannot fulfil automatic sync with the existing collection. Qualify writes by reading the edited entry back from the DJ application after restart. [Traktor collection recovery](https://support.native-instruments.com/support/solutions/articles/69000879494-how-to-restore-the-traktor-track-collection-from-a-backup) · [Serato library files](https://support.serato.com/hc/en-us/articles/204022904-What-is-in-the-Serato-folder) · [Serato Cue Points](https://support.serato.com/hc/en-us/articles/226518228-Cue-Points)

## Acceptance

- Link existing entries in both apps without duplicating tracks or moving media. Preserve playlist order and folder placement.
- Transfer supported changes in both directions. Verify keys, beat grids, Hot Cues and saved loops by reading the actual destination. Preserve deliberate clears and unrelated metadata.
- Remember the last common revision for each link. Merge independent changes. Retain conflicting revisions for review. Replaying a transfer must leave the collection stable.
- Detect a changed, moved or unsupported target. Use a supported transaction or defer the write. Retain recovery data and preserve the user's library.
- Defer work while GenErik DJ plays, loads or records. Keep audio files and device-local playback state in place.
- Demonstrate the workflow on a disposable copy of each supported collection before enabling automatic write-back.

## First check

The [disposable rekordbox harness](../testing/rekordbox-roundtrip.md) extends the [synthetic XML fixture](fixtures/rekordbox-roundtrip.xml) with two generated WAVs and 16 cases. The comparator checks that the same tracks retain their exported TrackID values. It checks grid segments, Hot Cues, memory cues, both loop types, deliberate clears and playlist order.

Add the WAVs to an empty disposable rekordbox collection and export it before importing XML. Apply the edits, restart rekordbox and compare the next export. Replay the import and check again. Make reverse-direction edits in rekordbox and capture a separate export.

## 10 December 2026 qualification check

The local environment has no app matching rekordbox in `/Applications`, no mounted vendor-media volume, and no vendor-generated collection file in the project. The only available XML is the synthetic fixture above. The local `NSFileCoordinator` transaction test proves a recoverable write to a normal file; it does not prove that rekordbox imports that file into the same existing collection entry.

Official documentation adds a path risk. The developer guide says to select a generated XML file as the Bridge `Imported Library`. The rekordbox 7.3.0 manual describes XML tracks as addable to Collection and XML playlists as importable into Playlists. It does not describe applying edited XML fields to the same existing native Collection record. This evidence does not prove that such a round trip is impossible, but it does not support a two-way writer claim. [Developer guide](https://rekordbox.com/en/support/developer/?lang=en) · [rekordbox 7.3.0 manual, XML library](https://cdn.rekordbox.com/files/20261125175011/rekordbox7.3.0_manual_EN.pdf#page=19) · [rekordbox 7.3.0 manual, playlist import](https://cdn.rekordbox.com/files/20261125175011/rekordbox7.3.0_manual_EN.pdf#page=46)

OneLibrary does not close this gate. AlphaTheta documents USB export of playlists and track data for compatible hardware. It warns that full compatibility between DJ applications is not guaranteed. Its current software list shows rekordbox, marks Traktor Pro 4 as available in the coming months, and does not list Serato. This does not establish iPad access or write-back to any existing vendor collection. Do not count OneLibrary as support for the three requested connectors without separate same-entry round-trip evidence. [AlphaTheta OneLibrary compatibility and FAQ](https://alphatheta.com/en/onelibrary/)

Serato says iOS crate changes sync through a Serato account and appear in desktop Serato. Its documented computer transfer sends desktop crates to the iOS app. GenErik still needs to qualify its own path to the same desktop tracks and crates. [Serato iOS crates](https://support.serato.com/hc/en-us/articles/17923584393871-Crates-in-Serato-DJ-for-iOS) · [Serato iOS transfer](https://support.serato.com/hc/en-us/articles/18042171009167-Adding-files-to-the-Serato-DJ-for-iOS-Library)

Serato says Hot Cues are saved to the track file. Its current iOS metadata editor writes fields such as BPM and key directly to the audio file. Erik has approved tag-only metadata writes, with the encoded sample payload kept byte-for-byte identical and no re-encoding. A disposable-library qualification must verify the exact tag fields and read-back behaviour. [Serato Cue Points](https://support.serato.com/hc/en-us/articles/226518228-Cue-Points) · [Serato iOS track metadata](https://support.serato.com/hc/en-us/articles/17923590139535-Editing-Track-Metadata)

The shared batch transaction now retains original bytes and replacement data before the first write. It records each attempt before applying it. If a batch fails or the app exits, recovery restores only files whose current revision matches the attempted replacement. It keeps recovery copies and reports files it cannot restore. These checks use disposable local files. The Serato connector still needs qualified track identity, provider access after restart, and proof that its tag writes preserve the encoded sample payload. [Batch recovery evidence](#r994-batch-recovery)

Task 1 remains open. Do not implement or claim the rekordbox writer until a disposable collection from a named rekordbox version can be imported, restarted and checked for the same existing record in both directions. Required evidence: the vendor-generated XML and the exact app version, plus access to verify the round trip or a recorded post-restart result from that disposable collection.

A disposable database snapshot can help identify the native records and compare their values after import. Inspect a read-only copy. A snapshot alone does not show that the app accepts updates to an existing record.

### 12 December 2026 harness check

All 52 focused harness tests passed on the Mac. A fresh sandbox in `TestBuilds/r994-rekordbox-qualification/` contains two WAVs and 16 XML inputs. Its exports and reports directories are empty. A vendor application, its exact version and its exports before and after restart are still required for qualification.

### Device return path in rekordbox 7.3.0

The **CUE / GRID / INFO** action and **Update Collection** return cues, beat positions and ratings from a synced USB device or SD card. AlphaTheta requires the tracks to still exist in the Collection on the computer that exported them. This path has an explicit link to existing tracks. The manual documents changes from a DJ player. GenErik access from iPad, additional fields and repeat-safe read-back still need proof. [rekordbox 7.3.0 manual, device return](https://cdn.rekordbox.com/files/20261125175011/rekordbox7.3.0_manual_EN.pdf#page=53)

The [single-cue XML probe](../testing/rekordbox-roundtrip.md#first-native-check-with-one-hot-cue) starts from the actual disposable export and moves pad A on an existing track. The receipt checks that the track ID and unrelated preparation data survive. The check awaits a signed-in rekordbox session with an empty test collection. The XML probe remains the first qualification step. If it fails to update the existing entry, capture that result before testing the device route. Use a disposable device export from the same test collection and compare the Collection IDs before and after **Update Collection**. Confirm access to the same files through the iPad document picker before choosing this path for a connector.

On 14 December, the Mac application folders and indexed app inventory contained no rekordbox bundle. The first native restart and same-entry read-back still need the disposable signed-in setup. The existing host tests verify the probe and staged edits.

### Native rekordbox database captures

The pinned public XML exports report versions 5.8.6 and 6.6.2. Both pass the collection XML reader. Each has six tracks and 11 grid markers. The 5.8.6 export also holds eight memory cues and four playlist memberships. The 6.6.2 export has zero position marks and zero playlist memberships. [pyrekordbox XML example](https://pyrekordbox.readthedocs.io/en/stable/tutorial/xml.html) · [Pinned public fixtures](https://github.com/dylanljones/pyrekordbox/tree/50b4604d98dfd52740aa9e76d80c3a32dfa451ba/.testdata)

The published plaintext desktop database has six tracks with distinct native IDs and UUIDs. The 6.6.2 XML and the database share six track titles. Their TrackIDs and full paths have zero exact matches. Treat these files as separate captures. Use XML and database copies from the same collection state before interpreting an identity change.

```sh
python3 tools/compare_rekordbox_db_capture.py before.sqlite after.sqlite \
  --before-xml before.xml --after-xml after.xml
```

The command opens authorised plaintext captures in read-only mode. It checks native track IDs and UUID changes, both cue tables, key fields, folders and playlist membership rows. Optional XML exports link tracks through unique full media paths. The report retains unmatched and ambiguous counts and identifies missing tables. Use closed backups with matching schemas and no pending SQLite journal.

A controlled tempo edit on a copy of the public database changed one existing track. The other five tracks and the other compared rows kept their values. Six new capture tests, 52 rekordbox XML tests and six Serato capture tests passed. The local receipt and fixture hashes are in `TestBuilds/r994-rekordbox-native-reference/`.

The public v7 fixture failed the plaintext header check. Current-version qualification still needs paired XML and native captures from a named desktop version and an app read-back after restart. [Pinned rbox fixtures](https://github.com/dylanljones/rbox/tree/6d16c7b0047e1338e644346499d9daba647875d8/.testdata/RBv7)

### Compare expected rekordbox read-back and native identity

The optional `--expected-xml` check compares the intended edit with the post-restart Collection export. It also verifies the same native IDs, unique UUIDs and paths for the linked tracks. The receipt records hashes for both database captures and all three XML inputs. [Capture procedure](../testing/rekordbox-roundtrip.md#check-native-track-identity-tempo-and-hot-cues)

For a requested average BPM edit, the check also compares the native `BPM` value before and after. A matching XML export fails if the native value stayed the same. [Native track fields](https://pyrekordbox.readthedocs.io/en/latest/formats/db6.html#djmdcontent)

The BPM checks used a pinned six-track plaintext database and synthetic XML exports. They verified a 128 to 129 BPM change and the reverse edit on one native record. The unchanged database failed with the same expected XML. Evidence is in `TestBuilds/r994-rekordbox-native-readback/`.

The 14 December check also requires changed Hot Cue positions in active native `djmdCue` rows on the linked track. A synthetic move from 1.000 to 1.250 seconds and its reverse passed on copies of the public database. The comparison failed when the export showed the new position and the native cue stayed at 1.000 seconds. The 92 focused tests also covered a wrong track, wrong pad, duplicate active cue, hot-loop end and an explicit clear. Evidence is in `TestBuilds/r994-rekordbox-native-hotcue/`. The target rekordbox app and a disposable macOS user with an empty collection are still needed for an in-app restart and reverse edit.

### Native playlist identity and order

The native report compares ordinary playlists and folders by native ID and unique UUID. It checks folder ancestry separately from member order, keeps repeated track occurrences and treats an ambiguous order as unverified. An XML playlist links to a native playlist only when its full folder path is unique and its ordered members match the native records in the same capture. [Rekordbox v6 database fields](https://pyrekordbox.readthedocs.io/en/latest/formats/db6.html)

The public v6 database and XML share a playlist path with two native candidates. The report leaves the link ambiguous. A controlled edit on copies of that database retained the playlist ID and UUID through a folder move and changed its order from two to three occurrences. Both generated XML exports linked to the same record. The captures and public source retained their file digests. Receipts are in `TestBuilds/r994-rekordbox-native-playlists/`. Actual rekordbox restart and iPad provider access remain open.

All 72 rekordbox capture and fixture tests passed. Six related Serato database capture tests also passed.

### Read verified playlist identities from a saved export

The capture comparison can export the XML digest and opaque native record fingerprints. The provider reader uses that report to resolve the current paths of already linked playlists and folders. It checks the exact XML bytes, the stored record fingerprints and the member count. A folder move can keep the same playlist ID. A reused ID with a different fingerprint stops the read. [Capture and report steps](../testing/rekordbox-roundtrip.md#check-native-playlist-identity)

The saved link keeps its native record fingerprint across reloads. The reader preserves repeated members in their exported order. Vendor restart checks and write-back remain open.

The host checks passed 150 Swift tests and 73 rekordbox fixture tests. They cover a saved link reopened after a folder move, repeated tracks, a stale export and a replacement record. Evidence is in `TestBuilds/r994-rekordbox-playlist-identity/`.

### Preserve local playlist order and folder placement

The collection file can store nested folders with stable UUIDs and repeated track occurrences in one playlist. Older flat playlists reopen at the root. A reviewed edit keeps the playlist UUID and name, and replaces only its member order and parent folder. A stale playlist or a missing target folder stops the edit. The ordinary **Add to playlist** action still avoids adding duplicate tracks.

The browser keeps the stored order in playlist view and gives repeated tracks separate rows. The playlist list and picker show the folder path. Vendor playlist linking and write-back still require qualified captures. [Collection storage](../../Replica/Sources/TDJCore/CollectionPlaylists.swift) · [Browser projection](../../Replica/Sources/TDJCore/LibraryBrowserProjection.swift)

All 51 focused host tests passed. They cover save and reopen, existing flat lists, stale edits, invalid folder cycles, repeated rows and browser filtering. Evidence is in `TestBuilds/r994-local-playlist-fidelity/`.

### Compare and stage linked local playlists

The sync store can retain reviewed links from native playlist and folder IDs to GenErik UUIDs. The local adapter compares the current order and folder placement with the vendor snapshot and the last agreed values. Before staging a local edit, it compares the inputs again and checks that the requested members and destination exist through the recorded links. It can clear the membership, preserve repeated tracks or move an existing playlist to a linked folder.

The adapter checks the saved collection against the vendor snapshot before it advances the agreed order or folder. An outgoing edit stays pending until both sides report the same value. The current path stages local data for an existing link. Write-back and app restart qualification remain open. [Playlist adapter](../../Replica/Sources/TDJCore/ExternalLibraryLocalPlaylistSync.swift)

All 147 focused host tests passed. A save and reopen retained the same playlist UUID, the repeated members and the destination folder. The checks also cover deliberate clears, stale inputs, duplicate links, unverified members and independent outgoing changes. Evidence is in `TestBuilds/r994-local-playlist-sync/`.

### Save reviewed playlists through the shared collection writer

Both browser layouts use the same collection and serial file queue. Each add or reviewed sync edit starts from the latest saved file. GenErik publishes the edited playlist after the atomic save and checks the vendor snapshot again before it updates the last agreed state.

A concurrent edit can make a review stale. If the vendor changes after the save, GenErik retains the local edit and asks for another comparison. An active performance defers the sync. [Shared writer](../../Replica/Sources/TDJInterface/LibraryCollectionPlaylists.swift) · [Reviewed save](../../Replica/Sources/TDJInterface/LocalPlaylistSync.swift)

All 47 focused host tests passed. They cover concurrent browser adds, save and read-back, stale reviews, a changed vendor export, protected playback, shutdown and browser scroll state. Evidence is in `TestBuilds/r994-playlist-writer-integration/`.

### Link existing playlists and folders in Settings

For a saved rekordbox export, **Link playlists and folders** lists records verified by the selected report. It shows both folder paths and requires an explicit pair. The app rechecks the export, the native identity, the saved collection and the saved links before it records the pair. [Link procedure](../testing/rekordbox-roundtrip.md#check-native-playlist-identity)

The first playlist checkpoint records matching order only when the audio links verify every member. It records matching placement through saved folder links or at the root. Other fields remain unknown. Link setup saves the association and the agreed fields. Vendor restart qualification remains open.

All 151 focused Swift tests and 73 rekordbox fixture tests passed. The settings test covers matching and differing member order, a stale export and a repeated save. Evidence is in `TestBuilds/r994-rekordbox-playlist-link-setup/`.

### Review and apply linked playlist changes in Settings

**Review playlist changes** compares the selected report and saved export with GenErik's collection and the last agreed state. The review shows track order and destination folder paths. It keeps outgoing changes visible as pending. A conflict or an unlinked destination folder blocks batch apply. [Review procedure](../testing/rekordbox-roundtrip.md#review-linked-playlist-changes)

**Apply to GenErik** checks both libraries again and saves the approved local changes through the same writer as the browser. The checkpoint advances after read-back. **Record matching playlist fields** records new agreement when the two libraries already match. Vendor write-back remains open.

All 151 focused Swift tests and 73 rekordbox fixture tests passed. The settings test covers a stale export, a conflicting order, a pending outgoing move, matching placement and an approved move into a linked folder. Evidence is in `TestBuilds/r994-rekordbox-playlist-review/`.

### Accept one verified playlist conflict value

**Use rekordbox value** applies a single conflicting order or folder value to GenErik. An order choice requires verified audio links for the current and incoming members. A move requires a linked destination folder or a verified move to the root.

The app rechecks both libraries before saving the choice. It records only the selected field after read-back. Other conflicts and pending changes remain available for the next comparison. [Review procedure](../testing/rekordbox-roundtrip.md#review-linked-playlist-changes)

All 154 focused Swift tests and 73 rekordbox fixture tests passed. The checks cover deliberate clears, unverified members and destinations, stale review, and recording only the chosen field. Evidence is in `TestBuilds/r994-rekordbox-playlist-conflicts/`.

### Create folders and move playlists on iPad

The Playlists pane has a **Playlist folders** menu. Use **New folder** to create a folder at the root or inside an existing folder. Use **Move selected playlist** to change the placement of a GenErik playlist. [Folder setup steps](../testing/rekordbox-roundtrip.md#create-local-playlist-folders-on-ipad)

The shared writer checks the current placement and destination before it saves a move. It keeps the playlist ID and its current members, including repeated tracks and concurrent additions. A move leaves the last agreed sync state intact. The next comparison can show the local placement as a pending change.

All 152 focused Swift tests passed. The folder test covers nested creation, moves to and from the root, concurrent additions, stale placement and a missing destination. Evidence is in `TestBuilds/r994-ipad-playlist-folders/`.

### Native rekordbox beatgrid evidence

The native comparison can also inspect the analysis files that contain individual beat positions. Use the analysis roots that match the closed database captures. For each root, select the folder that contains `PIONEER/USBANLZ`. [Native analysis path](https://pyrekordbox.readthedocs.io/en/latest/formats/db6.html) · [Beatgrid data](https://djl-analysis.deepsymmetry.org/rekordbox-export-analysis/anlz.html#_beat_grid_tag)

```sh
python3 tools/compare_rekordbox_db_capture.py before.sqlite after.sqlite \
  --before-xml before.xml --after-xml after.xml \
  --before-analysis before/share --after-analysis after/share
```

The comparison requires the same native content ID, unique UUID and unique media path in both captures. The embedded `PPTH` path must also match the native media path. The `PQTZ` result includes the beat count, digest and first changed beat. The index starts at zero. The `PQT2` result compares the complete extended grid tag by digest. Missing files, unresolved paths and unsupported tag layouts remain unverified. An explicit empty grid has zero beats. [Analysis tags](https://pyrekordbox.readthedocs.io/en/latest/formats/anlz.html)

A controlled edit in a public USB analysis copy moved the second of 368 beats by 11 ms. The checker found that change with identical database bytes and an unchanged extended grid. The public desktop sample had an unresolved media path and remained unverified. The test used synthetic database links and preserved the downloaded fixtures. All 64 focused rekordbox tests passed. The local receipt is in `TestBuilds/r994-rekordbox-analysis/`. Vendor read-back after restart remains open. [Pinned public fixtures](https://github.com/dylanljones/pyrekordbox/tree/50b4604d98dfd52740aa9e76d80c3a32dfa451ba/.testdata)

### Primary and extended grid agreement

The native comparison now reports `grid_pair` for each capture. For the observed `PQT2` layout it compares the declared beat count, first and last beats, and the primary-grid checksum with `PQTZ`. The whole-tag digest still records changes to the extended bytes. Matching fields establish consistency for these checks. The per-beat extended encoding remains opaque. Missing tags and other layouts leave the pair unverified. [Extended grid layout](https://pyrekordbox.readthedocs.io/en/latest/formats/anlz.html#pqt2-extended-nxs2-beat-grid-tag)

The untouched public desktop and USB pairs passed with 257 and 368 beats. The 11 ms edit in the USB copy changed an interior beat. The checker reported a checksum mismatch after the edit because the original extended grid stayed in place. In a sample of 1,000 analysis pairs from the synthetic T5 export, every `.DAT` held a primary grid and no `.EXT` held an extended grid. The archive supplies primary-grid fixtures. Vendor read-back after restart still requires actual before and after exports. All 66 focused rekordbox tests passed. The receipts are in `TestBuilds/r994-rekordbox-grid-consistency/`.

### Collection XML reader

TDJCore can now read rekordbox 1.0.0 XML into vendor records. It retains the original bytes, track attributes, each tempo marker, Hot Cue, memory cue, and loop. It resolves both playlist key types and retains folder paths, order and repeated memberships. Ambiguous track identities, invalid references and malformed records stop the read. The parser limits documents to 32 MiB, 400,000 elements, 32 levels and 64 attributes per element. [AlphaTheta XML format](https://cdn.rekordbox.com/files/20200410160904/xml_format_list.pdf)

The reader accepted the pinned 5.8.6 and 6.6.2 exports and all 16 disposable harness inputs. A separate 6.6.2 fixture failed because its declared playlist counts disagreed with the file. Each accepted case retained its original source bytes. The 33 focused Swift tests and the iOS ARM64 type check passed. The evidence is in `TestBuilds/r994-rekordbox-xml-reader/`. [Reader](../../Replica/Sources/TDJCore/RekordboxXMLDocument.swift)

### Map linked collection records

The sync reader assigns the exact XML digest as the source revision. An existing audio link supplies identity, sample rate and playable bounds. The reader maps keys using the declared notation. It maps fixed and adaptive 4/4 grids, retaining each supported marker at its source time. A final segment retains the following tempo. Inconsistent bar phase, timing, meter and audio bounds leave the grid unknown.

The reader maps a complete Hot Cue report into the eight sync-owned slots, including loop bounds and labels. An empty, incomplete or unsupported report leaves the cue map unknown. Existing playlist and folder links supply IDs. Members retain order and repeats. If a member has no native track ID, the order stays unknown.

The two pinned exports reproduced all 20 adaptive marker positions and bar phases using clocks derived from the fixture metadata. All 37 focused Swift tests passed. They cover separate tempo segments, different file clocks, missing source links, unsupported grids, out-of-bounds loops and incomplete playlist order. Evidence is in `TestBuilds/r994-rekordbox-sync-reader/`. The production write path and application restart check remain open. [Sync reader](../../Replica/Sources/TDJCore/RekordboxXMLReader.swift)

### Keep reviewed track links across restarts

The sync store keeps reviewed track links with the last common snapshot. Each link binds the vendor record ID and a digest of its canonical location to a local track ID. It also keeps the expected media fingerprint for each side. Older sync records open with no links. The store rejects ambiguous links and links from another collection before it replaces saved state.

The rekordbox reader checks the native ID, location and current provider fingerprint before it uses the local track's verified analysis and clock. A missing fingerprint, reused ID, moved path or changed audio leaves the media link unknown. The local cue adapter uses the same reviewed links. Provider access and fingerprint collection on iPad, vendor write-back and post-restart read-back still need qualification. [Sync store](../../Replica/Sources/TDJCore/ExternalLibrarySyncStore.swift)

All 86 focused Swift tests passed, along with the iOS ARM64 syntax and Swift formatting checks. The reopen tests cover older records, ambiguous links, changed media at the same path, a changed vendor ID and a changed local fingerprint. Evidence is in `TestBuilds/r994-saved-track-links/`.

### Verify approved provider media

The read-only provider path takes a selected XML export and a set of approved media URLs. It opens a media file only when the current XML has the reviewed native ID and canonical location. It streams the file through SHA-256, then checks file identity, size and modification time again. An unreadable or changed file leaves the link unknown. The XML location never supplies a provider URL.

The provider read enforces the existing 32 MiB XML limit before parsing. File reads, XML parsing and field mapping check the performance gate. A pause discards the partial result and releases access to the file. [Provider reader](../../Replica/Sources/TDJInterface/RekordboxProviderReader.swift)

All 90 focused Swift tests and the iOS ARM64 syntax check passed. Disposable files verify the correct scope, a changed file at the same location, replacement during hashing, playback deferral and the XML size limit. Evidence is in `TestBuilds/r994-rekordbox-provider-read/`. iPad provider access after restart and same-record changes in the vendor app remain open.

### Reopen approved provider files

The sync state can retain a bookmark for the selected rekordbox export and a bookmark for each reviewed media link. The reader creates bookmarks while it has file access. It resolves them without prompting or mounting a volume, checks the recorded location and starts a fresh access scope before it reads the file. Older sync records still open. Select an export before starting a saved comparison from one of those records.

A stale, moved or revoked export requires selection again. A missing or inaccessible media grant leaves only that track unresolved. The reader still checks the reviewed native ID, XML location and current audio fingerprint. The scope opens independently for each file and closes after the read. [Provider reader](../../Replica/Sources/TDJInterface/RekordboxProviderReader.swift)

All 92 focused Swift tests and the iOS ARM64 syntax check passed. The host tests reopen a saved state, reread an edited export and reject a moved export and revoked access. They use Apple bookmarks for disposable files and inject access decisions. iPad file-provider access after restart and vendor round trips still need qualification. Evidence is in `TestBuilds/r994-rekordbox-reopen/`.

### Create the first reviewed track links

The setup service takes a selected rekordbox export and explicit record-to-file selections. It links a record only when the selected media has exactly one existing GenErik track with the same file hash. It rejects unmatched or ambiguous selections before it can save a link. It uses the export's native ID and canonical location and keeps the selected file's bookmark.

The preview shows the proposed track pairs. Confirmation opens the files again and checks the reviewed evidence against the current local library. The first common snapshot records agreed grids and observed cue fields. Differences remain unresolved for review. Saving creates one new sync record and protects an existing record for the same export. Track entries and media stay in place. [Link setup](../../Replica/Sources/TDJInterface/RekordboxLinkSetup.swift)

All 108 focused Swift tests and the iOS ARM64 syntax check passed. The host tests create and reopen a link, confirm an agreed grid, retain a differing memory cue for review, and refuse an ambiguous match, changed export or second save for the same export. Evidence is in `TestBuilds/r994-first-rekordbox-link/`.

### Set up rekordbox links in Settings

The developer iPad build opens **rekordbox links** from **Library & Preparation**. Select an XML export, choose one or more records and select the audio file for each record. **Review matches** checks the selected files and shows their matching GenErik tracks. **Save links** confirms the pairings. The page lists saved exports and their linked-track counts when opened again.

The settings workflow checks the export revision shown when the tracks were selected. A changed export requires a fresh selection. It uses a private sync store in the workspace. Setup yields during playback or recording. [Settings workflow](../../Replica/Sources/TDJInterface/RekordboxLinkSettings.swift)

All 110 focused Swift tests and the iOS ARM64 syntax check passed. The host tests exercise export selection, match review, confirmation, reopening saved links and rejecting an export edit after the records were listed. The physical iPad picker and page remain unverified. Evidence is in `TestBuilds/r994-rekordbox-setup-controls/`.

### Review linked grids and cues in Settings

**Review changes** opens a saved export from the developer settings page. Compare beat grids or confirm the cue fields covered by the export before comparing cues and loops. The review shows tracks, proposed values and any conflicts. It shows changes for rekordbox as pending. A conflict blocks **Apply to GenErik**.

Applying uses the existing revision and performance checks. GenErik saves the reviewed local changes and records agreement after read-back. Coverage choices also apply during first-link setup, so the common snapshot can record cue fields that agree at setup. Physical iPad review and vendor write-back remain open. [Review page](../../Replica/Sources/TDJInterface/RekordboxSettingsReviewView.swift)

All 113 focused host tests passed. They verify the exact grid preview, the saved memory-loop bounds, pending changes for rekordbox and rejection of competing cue edits. The test log is in `TestBuilds/r994-rekordbox-review-controls/green.log`.

### Review musical keys from a linked export

In **Review changes**, choose the export notation and review its keys. GenErik compares readable keys on verified tracks with the last agreed values. Use **Record matching keys** to establish agreement on an existing link when both libraries report the same key. This action records the agreement without editing the tracks.

Approve an incoming change to save a key correction in GenErik. The correction uses the existing key edit history. The review preserves grid locks and cue preparation, and requires the affected tracks to be unloaded. It keeps outgoing keys pending and shows competing values as conflicts. A missing or unreadable key remains unknown. Vendor write-back and physical iPad review remain open.

All 129 focused tests passed. The host checks cover notation, loaded-track protection, existing links, read-back and key conflicts. The test log is in `TestBuilds/r994-rekordbox-key-review/green.log`.

### Accept a selected rekordbox conflict value

**Use rekordbox value** applies the chosen key, grid, Hot Cue field or memory list to the linked GenErik track. It checks the export, local revision and saved link again. Missing values and unverified track links require a new comparison or an updated link.

When both apps report complete Hot Cue maps and share a known prior map, the choice uses rekordbox for competing slots. GenErik keeps independent local slots and records agreement only where both apps report the same value on read-back. Other reviewed changes remain available for comparison. The source XML stays read-only.

All 132 focused host tests passed. They cover key and memory-loop choices, independent Hot Cue slots, deliberate clears and rejection of a changed media file. The evidence is in `TestBuilds/r994-rekordbox-conflict-choice/`.

### Retain memory cues and loops

The shared model stores a complete memory cue and loop list in its own track field. The list keeps order, labels, repeated positions and loop ends. Older snapshots and proposals remain readable. An omitted field stays unknown. The rekordbox reader maps complete reports on the linked audio clock and leaves empty, incomplete or unsupported reports unknown.

The merge can apply a Hot Cue edit independently from a memory-loop edit. Different changes to the same memory list produce a conflict because the marks lack independent slot IDs. The transaction checks that a requested list was observed and that the staged document retains unrelated memory marks.

The 5.8.6 export supplied eight memory cues. The 6.6.2 control supplied none and remained unknown. The disposable loop-edit input supplied four memory records, including two loops. Positions, bounds and labels survived mapping and JSON read-back. All 56 focused Swift tests passed. The receipts are in `TestBuilds/r994-sync-memory-marks/`. [Snapshot model](../../Replica/Sources/TDJCore/ExternalLibrarySync.swift)

### Stage edits to local performance preparation

The local cue adapter captures the linked audio identity, clock, Hot Cues and memory lists. The revision also covers reserved grid slots. A reviewed edit applies to the latest preparation only when this revision matches. It preserves unrelated settings, rejects invalid loop bounds and keeps GenErik's grid cues out of the exported Hot Cue slots. A cleared Hot Cue list also protects its empty slots from later legacy imports.

The staged result uses the existing `performance.json` storage. A save and reopen check preserves the memory-loop order and repeated entries. All 87 focused Swift tests passed. The evidence is in `TestBuilds/r994-local-cue-sync/`. The current adapter stages track cue fields. [Local cue adapter](../../Replica/Sources/TDJCore/ExternalLibraryLocalCueSync.swift)

### Apply reviewed local cue edits

The app stages reviewed cue edits on its background queue. It checks the existing playback and touch gate during preparation and before publishing. If library or performance state changes during staging, it checks the proposal again against the latest state. A newer linked cue makes the proposal stale. Unrelated preparation changes remain in place.

Accepted edits enter the app's ordinary performance save queue. The offline application checks cover a save and reopen, an unrelated setting changed in flight, a newer cue edit and playback protection activated during staging. All 77 focused Swift tests passed. Evidence is in `TestBuilds/r994-local-cue-apply/`. [Application path](../../Replica/Sources/TDJInterface/PerformanceModel.swift)

### Review cues from a saved rekordbox export

The app model compares a saved export with GenErik's current cues and the last common snapshot. The comparison uses the recorded links and the cue fields whose export coverage the caller has verified. It reports proposed changes in both directions and records conflicts. Opening a review makes no changes.

Before applying reviewed GenErik changes, the model opens the saved export again, rechecks the media and compares the current proposal against the review. Changed inputs require a new review. Accepted cues use the ordinary performance writer. Outgoing changes still require the qualified vendor write and read-back workflow. [Review and apply code](../../Replica/Sources/TDJInterface/RekordboxCueReview.swift)

All 94 focused Swift tests, Swift formatting and iOS ARM64 syntax checks passed. The host fixture verifies that a reviewed memory loop survives a save and reopen. Four stale-review cases cover changed XML, media, local cues and saved state. Evidence is in `TestBuilds/r994-review-rekordbox-cues/`.

#### Keep a reviewed Hot Cue through section preparation

In the Mac fixture on build 371 source, GenErik applied a reviewed Hot Cue called **Bass entry** at 2.5 seconds. Section preparation renamed the saved cue to **INTRO** and gave it the section colour. Reviewing the same export then proposed an outgoing change to rekordbox. The cue position stayed at 2.5 seconds.

Section preparation now refreshes names and colours only for cues created by automatic section preparation. The imported cue survived the save and section refresh. Reviewing the same XML again produced no writes or conflicts. All 11 focused Mac cases and 94 rekordbox harness tests passed. The vendor restart still requires the exact app and a signed-in disposable profile. Evidence is in `TestBuilds/r1064-preserve-named-imported-cues/`. [First native check](../testing/rekordbox-roundtrip.md#first-native-check-with-one-hot-cue)

#### Keep cleared Hot Cue slots empty

In the Mac fixture on build 372 source, GenErik applied a reviewed move from pad A to pad B. The first section preparation then filled the cleared pad A with an automatic cue. Reviewing the same export proposed sending that extra cue back to rekordbox.

GenErik now records empty slots when a reviewed edit removes a cue. It creates the protection record even on tracks without prior cue import history. Pad A stayed empty after section preparation and save. Reviewing the same XML again produced no writes or conflicts. All 15 focused Mac cases passed, including an explicit whole-bank clear through the local adapter. Evidence is in `TestBuilds/r1065-preserve-cleared-linked-cues/`.

### Confirm the shared cue checkpoint

After the performance save completes, the app reads the saved cues and verifies the approved rekordbox export and media again. It updates the last common snapshot for cue fields that both sides report at the same value. An unverified local save leaves the checkpoint in place. A later review can record agreement once the save succeeds, even when it needs no further cue edits.

The update keeps pending cue differences, unrelated fields and the whole-library revision markers. It replaces the saved checkpoint only if the previous state still matches. A second vendor edit then compares against the most recent confirmed cue value. [Checkpoint verification code](../../Replica/Sources/TDJCore/ExternalLibraryLocalCueSync.swift)

All 96 focused Swift tests and the iOS ARM64 syntax check passed. The host tests cover two successive incoming loop edits, a pending outgoing Hot Cue, save failure and retry, and a newer checkpoint written by another store instance. Evidence is in `TestBuilds/r994-confirm-cue-checkpoints/`.

### Apply reviewed local beat grids

The local sync adapter compares linked beat grids with the last common snapshot. A reviewed update replaces the whole fixed or adaptive grid. It keeps the adaptive anchors, source clock and bar phase from the reviewed map. The library service preserves unrelated track preparation and records a deliberate clear as a manual correction. An unobserved grid supplies no update.

The service validates the latest local grid revision, linked audio clock and every target before it saves the batch. A locked grid, protected track, invalid update or closed performance gate stops the batch. The save uses the existing atomic workspace writer. App review controls, vendor write-back and physical playback acceptance remain open. [Local grid sync](../../Replica/Sources/TDJCore/ExternalLibraryLocalPreparationSync.swift)

All 103 focused Swift tests and the iOS ARM64 syntax check passed. The host cases save and reopen fixed and adaptive grids, preserve an explicit clear, and reject an unsafe two-track batch. They cover a locked grid, a newer edit, a busy gate, a mismatched clock and a protected track. Evidence is in `TestBuilds/r994-reviewed-external-grids/`.

### Review grids from a saved rekordbox export

The app model opens the saved export and compares its linked grids with GenErik and the last common snapshot. Applying a review repeats the comparison before requesting a library save. Tracks on a deck and tracks with pending preparation remain protected. A deck load or replacement during staging invalidates the protection check before the save.

The app reads the saved library and verified export again before it updates the last common grid values. It records only matching grids on matching linked media. Cue and key history stay in the common snapshot. App review controls, vendor write-back and physical playback acceptance remain open. [App grid review](../../Replica/Sources/TDJInterface/RekordboxPreparationReview.swift)

All 105 focused Swift tests and the iOS ARM64 syntax check passed. The host tests apply a fixed grid and then an adaptive grid for the same record. They verify exact anchor positions after reopening the library and reject a stale export and a newly loaded target. Evidence is in `TestBuilds/r994-saved-rekordbox-grids/`.

### Recall stored memory cues and loops

The loop-length menu in the existing deck utility strip offers stored memory points when the loaded track has them. Choose **Park at memory cue or loop** to pause that deck at the stored source frame. A memory loop keeps its exact start and end for the next Play. A memory cue clears the previous loop. The menu retains the saved order and repeated entries. Deck reloads and newer mark edits invalidate stale menu selections. [rekordbox memory call](https://cdn.rekordbox.com/files/20261125175011/rekordbox7.3.0_manual_EN.pdf#page=140) · [Deck controls](../../Replica/Sources/TDJInterface/PerformanceControls.swift)

The renderer uses the existing Stop path and retains Sync. Play requests source preparation at the parked location. An active Hot Cue contact retains ownership of the deck. In the native two-deck probe, the other deck advanced 4,096 frames with audible output in every block while the selected deck parked. All seven focused Swift tests passed, along with the Key Lock renderer check and iOS ARM64 syntax check. Evidence is in `TestBuilds/r994-memory-recall/`. The vendor write workflow, restart checks and physical iPad acceptance remain open. [Transport](../../Replica/Sources/CTDJTransport/TDJTransport.c)

## R994 Traktor Pro NML qualification

Three public samples have NML version 20 and the program label `Traktor Pro 4`. The labels omit the patch version. All 16 collection entries have an `AUDIO_ID` and one `CUE_V2/GRID` marker with its own BPM. Each entry also carries a track-level `TEMPO`. [Pinned public samples](https://github.com/wolkenarchitekt/traktor-nml-utils/tree/19faab47bbe15aa1ba6d3d418c87cb00995c7536/tests/fixtures)

The sample with playlist memberships has nine `TRACK` keys and 27 `STEM` keys. One track key exactly matches a listed entry's concatenated `VOLUME`, `DIR` and `FILE`. Keep the two key types and their original order. Verify the path link with a live collection.

The comparator pairs tracks by the exact `LOCATION` tuple of those three fields. It reports changes to `AUDIO_ID` at a paired location and reports a changed location as a removal and addition. It reports changed field names, nested grid markers, collection order, playlist differences and file digests. The output uses location digests in place of paths. The command requires UTF-8 NML up to 16 MiB and rejects duplicate collection locations.

### Compare two disposable NML captures

1. Record the exact Traktor Pro version.
2. Create a disposable collection with local tracks, fixed and flexible grids, key, Hot Cues, saved loops and nested playlists.
3. If stems are available, add them to a playlist.
4. After you close Traktor Pro, copy `collection.nml` into the first capture folder.
5. Edit one field on an existing entry in Traktor Pro.
6. After you restart Traktor Pro, check the edit on the same entry and check the playlist order.
7. After you close Traktor Pro, copy `collection.nml` into the second capture folder.
8. Compare the two captures.
9. Repeat for the other fields and for deliberate clears.

```sh
python3 tools/compare_traktor_capture.py before/collection.nml after/collection.nml
```

Keep the app's read-back evidence with each comparison. Traktor loads the collection at launch and updates it on close. Use disposable media if testing the restore workflow with Collection tags. That option can overwrite tags in the media files. [Collection file lifecycle](https://support.native-instruments.com/support/solutions/articles/69000879348-native-access-what-files-and-folders-does-traktor-pro-3-install-on-my-system-) · [Collection restore](https://support.native-instruments.com/support/solutions/articles/69000879494-restore-backup)

The Swift reference reader retained all 16 nested BPM markers. Nine synthetic comparator cases passed. They cover grid BPM, track tempo, key, cue and loop edits, duplicate identities, ordered playlist keys and unsupported input. A controlled edit to one public sample reported one changed grid at the same location and five unchanged tracks. All input file digests stayed the same. The local receipt is in `TestBuilds/r994-traktor-nml-reference/comparison-receipt.json`.

A disposable capture from the installed version still needs to show multiple flexible grid markers, saved-loop storage and native playlist links. The write from GenErik DJ and the return edit both need read-back after restart. Writable access through the iPad document picker remains open. [Traktor Pro 4.5.1 release notes](https://support.native-instruments.com/support/solutions/articles/69000881602-what-s-new-in-traktor-pro-4-5-1)

### Check a staged Traktor Pro edit after restart

Keep three disposable copies for a single track edit. Save the original NML, the staged
NML and the capture that Traktor Pro writes after restart. Record the exact application
version in `traktor_version`. Run the comparison on these copies.

```sh
python3 tools/compare_traktor_capture.py before/collection.nml restarted/collection.nml \
    --expected staged/collection.nml --traktor-version "$traktor_version"
```

The staged copy can change numeric tempo, key, grid and cue or loop values on one existing
entry. Its location, unique audio identity and other fields must agree with the original.
The comparison checks that the restarted capture retains the staged values, other tracks,
collection order and playlists. Equivalent decimal spellings compare equal. A mismatch
produces a report and a nonzero exit status. The report includes the three input hashes.

The 13 focused tests passed. The command accepted the controlled grid edit in the pinned
Pro 4 reference fixture and rejected the unchanged original as a read-back. Those checks
used fixture files with a test version label. Qualification still needs the exact vendor
version, the corresponding UI read-back and the reverse-direction capture. Evidence is in
`TestBuilds/r994-traktor-restart-receipt/`.

### Check an explicit Traktor cue or loop change

Use `--clear-cue-index` to select the mark in the original entry. Use `--add-cue-index` to select the mark in the staged entry. Count the entry's direct `CUE_V2` elements from zero, including grid markers. The selected mark must be an ordinary cue or a saved loop.

```sh
python3 tools/compare_traktor_capture.py before/collection.nml restarted/collection.nml \
    --expected staged/collection.nml --traktor-version "$traktor_version" \
    --clear-cue-index "$cue_index"
```

The staged file can add or remove one selected mark on an existing track. Keep the surviving marks, the grid and their order. The check requires a unique Hot Cue slot or a unique display order for a memory mark. The receipt records the operation, mark type, index, slot and three file hashes. An ignored edit fails the read-back check. [Traktor cue and loop controls](https://docs.native-instruments.com/online-guides/traktor-pro-manual/en/traktor-overview.html)

All 18 focused tests passed. The pinned Pro 4 capture supported a Hot Cue clear and restore on a track with a grid and playlist link. A synthetic saved loop passed both directions on the same track. Both ignored edits failed. The fixture receipts and file hashes are in `TestBuilds/r994-traktor-cue-readback/`. Native restart and writable iPad provider access remain open.

### Read linked tracks from a Traktor Pro capture

The qualification reader checks for a Traktor Pro 4 NML version 20 header, one declared collection and unique locations. It keeps the exact document bytes. The record key combines the exact `VOLUME`, `DIR` and `FILE` values with `AUDIO_ID`. A move or replacement changes the key, and a missing `AUDIO_ID` leaves the record unpaired. [Pinned version 20 samples](https://github.com/wolkenarchitekt/traktor-nml-utils/tree/19faab47bbe15aa1ba6d3d418c87cb00995c7536/tests/fixtures)

After a saved link and audio revision match, the reader can map the numeric key and a single fixed grid. The grid uses the BPM on its marker. Multiple grid markers stay in the raw capture. Traktor Pro uses grid markers to divide a flexible grid into tempo zones. [Traktor Pro 4 manual](https://www.native-instruments.com/fileadmin/ni_media/downloads/manuals/traktor/Traktor-Pro-4-Manual-English-170724.pdf#page=97)

When the caller confirms coverage, the reader maps ordinary Hot Cues, saved loops and ordered memory marks. It converts the marker times from milliseconds to source frames. Missing or ambiguous data stays unknown. Flexible grid mapping and vendor write-back remain open. The original TDJ1 preparation importer continues to use its version 17 profile. [NML timing reference](https://github.com/kLOsk/dub/blob/main/docs/spec/LIBRARY-FORMATS.md)

All 86 focused Swift core tests and nine Traktor comparator tests passed. A compiled probe mapped fixed grids and Hot Cues for all 16 tracks in the pinned samples and found the one changed grid at the same record identity. The probe used simulated audio revisions and clocks. Evidence is in `TestBuilds/r994-traktor-pro-linked-reader/`.

The wider host run found three analysis-equality failures on starting revision `e4b2b694`. The later check traced these failures to deep evidence added after the matching pass. The revised test checks each pass and verifies saved-loop retention. [Test evidence](fidelity-1.5.1.md#check-tdj1-preparation-at-each-analysis-pass)

### Reopen selected Traktor Pro provider files

The Traktor Pro qualification reader can inspect a selected collection through the same coordinated file access as rekordbox. A reviewed link can retain bookmarks for the collection and its selected audio files. Each read requests fresh access and checks that the saved bookmarks still resolve to the selected locations.

The reader fingerprints audio only for records that still match the saved link. If an audio file changes or its scope is revoked, its preparation fields remain unknown. A moved or revoked collection requires selection again. Playback deferral stops the read and releases the scope. Verification through the iPad document picker remains open.

All 114 focused Swift tests passed. They cover reopening saved links, revoked access, changed audio, a replacement record and a pause during fingerprinting. The host tests use simulated scope grants. Evidence is in `TestBuilds/r994-traktor-pro-provider-read/`.

### Review and save the first Traktor Pro track links

The qualification setup lists entries with a usable native identity. A review pairs each selected record with a file of the same name. The selected bytes must match one prepared GenErik track. Two selected records cannot claim the same track.

The setup reopens the collection and fingerprints the selected files before review and again before saving. A changed source revision or audio file invalidates the review. The first save records the reviewed links and bookmarks for the collection and audio. Only matching grids, cues and memory marks enter the common checkpoint.

All 116 focused Swift tests passed. The setup tests use a synthetic collection and simulated file access. Evidence is in `TestBuilds/r994-traktor-pro-link-setup/`.

### Check Traktor Pro links in Settings

In a developer build, open **Library & Preparation → Traktor Pro links**. Select a disposable Pro 4 collection and assign audio files to its existing records. Review the matches before saving. **Check saved access** reopens the collection and reports how many linked audio files still match.

This page saves links in GenErik DJ. It leaves cue coverage unverified. Actual iPad file access and vendor write-back remain open.

All 118 focused Swift tests passed. The Settings tests use a disposable synthetic collection and simulated provider grants. They cover saving, reopening, revoked access and deferral during deck loading. Evidence is in `TestBuilds/r994-traktor-pro-link-settings/`.

### Review and recall Traktor Pro saved loops

Open **Review tracks** on a saved Traktor Pro link. Confirm the cue groups that the disposable collection includes, then choose **Compare cues and loops**. If the fields differ without a common baseline, select the incoming value on the affected track.

The review checks the collection, selected audio and GenErik preparation again before applying the choice. It saves the approved value in GenErik DJ. The common checkpoint advances after both sources report the same value. Use the memory cue and loop menu to recall the saved loop on the deck.

If a grid occupies a Hot Cue slot, the reader leaves the Hot Cue group unverified. The grid and memory marks still have separate checks.

All 122 focused Swift tests passed. The offline replay parked at source frame 551,360.25 and kept the loop end at 617,510.25. Playback kept both bounds and produced audible samples. Evidence is in `TestBuilds/r994-traktor-pro-cue-review/`.

### Review Traktor Pro keys and fixed beat grids

Open **Review tracks** and compare musical keys or fixed beat grids. The review uses the
numeric key and the BPM and position on a single verified grid marker. Multi-marker grids
stay unverified.

The shared preparation workflow checks the linked audio and collection again before it
saves an approved change in GenErik DJ. If the field has no last agreed value, select
the Traktor Pro value in the conflict. Tracks on a deck stay protected. After the save,
the app reads both sources again before it records matching fields in the common checkpoint.
Vendor write-back and physical iPad acceptance remain open.

All 19 focused Swift tests passed. The Traktor Pro fixture saved a key and grid, then
accepted a second BPM edit against the saved checkpoint. It rejected a loaded track and a
review made stale by a multi-marker export. The rekordbox review tests also passed.
Evidence is in `TestBuilds/r994-traktor-preparation-review/`.

### Review Traktor Pro flexible beat grids

**Compare beat grids** reads fixed and flexible grids from linked tracks. Traktor starts a tempo zone at each marker. It spaces beats evenly between markers. [Traktor Pro manual](https://docs.native-instruments.com/ni-tech-manuals/traktor-pro-manual/en/advanced-usage-tutorials)

The first marker sets beat one. [Traktor Pro 4 beta tester notes](https://community.native-instruments.com/discussion/33279-traktor-pro-4-beta-tester-spotlight-zephry)

GenErik preserves the exact marker positions. It checks that the stored BPM and spacing identify one whole beat count for each zone. This check allows one source frame and rounding in the captured numbers. GenErik carries the beat count across markers. It uses the BPM from the last marker for the final zone. Incomplete and ambiguous grids stay unverified.

The three available Pro 4 exports contain 16 single-marker tracks. They establish the NML marker fields. The flexible-grid tests use constructed NML with those fields. A native multi-marker capture and same-entry read-back after restart remain open.

All 38 focused Swift tests passed. The Settings test reopened the saved grid and the common checkpoint and checked that the collection bytes stayed intact. Evidence is in `TestBuilds/r994-traktor-flexible-grid/`.

### Read linked Traktor Pro playlist order

An optional playlist read preserves ordinary playlist UUIDs, folder paths and ordered member positions. The reader checks each track key against the exact collection location. It reports an order only if every member has a current verified audio link. Repeated tracks keep their positions. Missing, ambiguous or stem keys leave the order unknown.

The folder path records where the playlist appears in the capture. The reader identifies playlists at the root. Nested folders still need a stable identity before the app can compare or apply moves.

The Swift reader matched an independent comparison of the three pinned captures. The captures contain 13 ordinary playlists and 36 member positions. One of nine track keys resolves to a collection entry. Twenty-seven positions use stem keys. The original files kept their SHA-256 digests. Evidence is in `TestBuilds/r994-traktor-pro-playlist-read/`.

All 132 focused Swift tests passed. The new cases cover a move with the same UUID, repeated tracks, incomplete order and changed bookmarked audio.

### Link and review Traktor Pro playlists in Settings

Open **Link and review playlists** on a saved Traktor Pro collection. Select an existing playlist from each library and save the pair. A changed capture or local collection requires a fresh selection.

**Compare playlist order** shows changes and conflicts. An accepted order keeps the existing GenErik playlist and its folder. The app records agreement after saving and reading the order back. Folder identity and vendor write-back remain open.

All 161 focused Swift tests passed. The Settings test rejected a stale pairing and saved a reviewed order with a repeated track. It checked the saved playlist identity, local folder and Traktor capture bytes. Evidence is in `TestBuilds/r994-traktor-pro-playlist-settings/`.

## R994 Serato SQLite qualification

Serato documents `Subcrates` in the `_Serato_` folder and includes it in export backups. Its migration guide separately requires the user’s Serato `Library` folder. Capture both locations to determine which files the installed version uses for crate membership and order. [Folder contents](https://support.serato.com/hc/en-us/articles/204022904-What-is-in-the-Serato-folder) · [Library migration and backup](https://support.serato.com/hc/en-us/articles/202305054-Backing-up-and-moving-your-library-to-a-new-computer)

An independent macOS test on one Serato DJ Pro 5.0.0 library observed crate additions and track path edits flowing from `root.sqlite` to `master.sqlite` after restart. The report also found a Serato-specific collation in the aggregate. Capture both files before selecting a connector write path. The current 5.2.0 release still needs its own round trip. [Independent 5.0 observations](https://github.com/LegendT/serato-crates-sync/blob/f639281b9b12b74779af385853b719f6f7e4e3e3/docs/internals.md#what-the-statements-about-serato-rest-on) · [Serato 5.2.0 release notes](https://serato.com/dj/pro/downloads/5.2.0)

Serato 5 stores Lucid Beatgrid data alongside the previous grid. An earlier Serato version can display the previous grid. Capture Fixed and Flexible edits separately and check that a Flexible edit retains the warp-marker timing and previous grid. Include a Cue Loop and a saved loop with its lock state. [Serato Fixed and Flexible beatgrids](https://support.serato.com/hc/en-us/articles/17557222838543-Fixed-and-Flexible-beatgrids) · [Serato release notes](https://serato.com/dj/pro/downloads/5.2.0)

### Compare two disposable SQLite captures

1. Create a disposable collection with two local tracks and nested crates. Record the installed Serato version and the initial values.
2. Close Serato and take complete copies of `root.sqlite` and `master.sqlite` into the first capture folder.
3. Reopen Serato and edit one field on an existing record. Restart Serato and verify the record in the app.
4. Close Serato and take complete copies of both databases into the second capture folder.
5. Compare the two folders. Repeat for crate order, folder placement, key, Fixed and Flexible grids, Hot Cues, loops and deliberate clears.

```sh
python3 tools/compare_serato_capture.py before after
```

The command uses read-only SQLite connections. It reports added and removed integer row IDs, changed columns, and file and schema digests. It scans ordinary tables without relying on vendor sort indexes. It reports which tables it could not compare. Use the report to check identity within each database. IDs are local to that database.

The command rejects mismatched schemas and non-empty SQLite journals. Use complete backup files so the comparison includes the latest committed edits. Compare the track copies with the tag checkers where the app writes audio-file metadata. Keep the vendor restart result with the comparison.

Six synthetic tests passed. They cover same-record edits, replacement IDs, an unavailable vendor collation, incompatible schemas and incomplete captures. The command also found the same membership-order change in each synthetic database and preserved all four file hashes. The receipt is in `TestBuilds/r994-serato-sqlite/`.

The current-version native capture, the GenErik-to-Serato write and access through the iPad document picker remain open.

## R994 Shared adaptive beatgrids

The shared sync model now stores either a fixed beatgrid or a validated
adaptive map. The map retains the source sample rate, downbeat offset and
every anchor. The three-way merge compares the complete grid as one field.
It reports a conflict when both sides make different edits to that field.

Existing fixed-grid snapshots keep their original encoding. Adaptive grids
use the same anchor bounds as the local engine. The transaction checks the
complete grid during staged read-back. A test adapter that replaces an
adaptive map with a fixed grid fails before the external file is replaced.
All 45 focused Swift checks and the iOS ARM64 syntax check passed.
Evidence is in `TestBuilds/r994-adaptive-sync-grid/`.

The public rekordbox XML examples each contain a track with multiple tempo
markers. The older export also has eight memory marks without Hot Cue slots.
Mapping those vendor fields, testing app read-back after restart and
qualifying the iPad provider remain open. [Pinned public XML exports](https://github.com/dylanljones/pyrekordbox/tree/50b4604d98dfd52740aa9e76d80c3a32dfa451ba/.testdata)

## R994 Staged single-document validation

The transaction checks the adapter's proposed document before it stages or
replaces a provider file. It compares the parsed document with the original
plus the approved field changes. The comparison requires the same library,
track and playlist IDs, media links and all other fields in the shared model.
An unresolved conflict stops the transaction before it reads the provider.

After replacement, the transaction checks the bytes against the verified update
and reads them through the adapter. A failed check uses the existing revision
guard before it rolls back. The regression tests cover duplicate tracks, a
changed media link, an unrelated cue clear and an unresolved conflict. Vendor
qualification must still check fields outside the shared model and confirm the
same entry after restart.

All four regression cases reproduced the previous failure and passed with
the fix. The 41 focused Swift sync tests and 52 rekordbox harness tests passed.
Evidence is in `TestBuilds/r994-staged-sync-identity/`.

## R994 batch recovery

The shared transaction uses coordinated revision checks for each replacement and restore. An app-private journal records the target URL and the original and proposed revisions. Recovery reverses attempted replacements in order from the last to the first. If a file has a newer revision or its backup fails the digest check, recovery leaves the target unchanged and keeps the backup path visible.

The host checks cover validation before the first write, duplicate targets, backups, late failure, loss of an acknowledgement, a newer edit, a corrupt backup and deferral during performance. All 36 focused sync checks passed in the host runner and the SwiftPM release run, including nine batch transaction checks. A separate process exited immediately after the first replacement. The next process restored the first file from disk and left the untouched second file in place. The host logs are in `TestBuilds/r994-batch-recovery.deTcFZ/`.

Process restart recovery resolves the stored bookmark for a file selected from a provider. Local files and older journals use the recorded URL. Qualify stable track identity and writable provider access before enabling recovery for a vendor library. [Selected file access](#restore-access-to-a-selected-file)

### Batch verification before completion

The transaction now reads every target again before it records a committed batch. This includes targets whose proposed bytes matched the original bytes. It checks the performance gate before each read and before it checks the revision.

The regression tests change an earlier file while a later replacement runs. The transaction keeps the external edit and restores its other replacement. If recovery leaves a file unresolved, the coordinator exposes the journal, the target, its backup and the reason. This applies to local coordinated file operations. Provider access after restart remains part of each connector's qualification.

All 39 focused sync tests passed in Xcode SwiftPM. The three new tests reproduced the previous failures. Test logs and source digests are in `TestBuilds/r994-batch-readback.Xcr73Y/`.

### Journalled single-document recovery

A single-document sync validates the adapter's proposed fields and sends the verified bytes through the shared journal.
The journal records the original revision, replacement revision and backup before it replaces the document.
It checks the stored bytes against the verified update. If playback starts after the write, the journal records deferred recovery.
The coordinator exposes the pending journal and the original backup. A later recovery call checks the revision to protect newer edits.

Before the change, the single-document path attempted to roll back as soon as the post-write playback check failed.
The regression now checks that the replacement stays in place while recovery is deferred and that a fresh transaction can restore the original.
A separate host process exited immediately after the coordinated replacement of a disposable local file.
The next process retained the backup, deferred while the gate was closed and restored the original bytes when idle.
A second restart run preserved a newer edit and kept the original backup in the pending journal.
All 31 focused sync tests passed.
The logs and restart probe are in `TestBuilds/r994-single-library-journal/`. Vendor-provider access after restart remains open.

### Playback gate at the provider boundary

The shared file access now checks playback protection and cancellation after it gets provider access. It checks again inside the coordinated read or write and immediately before it replaces the file. A gate denial drops the journal attempt for a replacement that never started. If an earlier replacement already changed a file, the journal keeps its backup and defers recovery until the gate opens.

The host tests delay provider access on disposable files. They check the first read, the first replacement, a later replacement, rollback and task cancellation. A deferred rollback retains its recovery receipt. A later idle pass restores the earlier file. The tests use macOS file coordination and leave iPad provider access and vendor read-back open.

All five cases reproduced before the change and passed after it. All 48 focused Swift tests passed. Logs and source hashes are in `TestBuilds/r994-coordinated-library-gate/`.

#### Pause during provider reads

The coordinated reader checks the playback gate between 1 MiB reads. Revision verification before replacement hashes the original in the same chunks. A pause during verification leaves the original file in place. The final gate check still runs immediately before the atomic replacement.

The local regression uses a disposable file with three full chunks and a short final chunk. It tests a pause during a plain read and during replacement verification. All 63 focused Swift tests and the iOS ARM64 syntax check passed. iPad provider access and timing remain open. Evidence is in `TestBuilds/r994-yield-during-provider-read/`.

#### Pause during library write staging

The journal writes recovery copies and proposed payloads in 1 MiB blocks. A pause discards the incomplete copy. An idle recovery pass removes partial payloads left by a stopped process and keeps complete backups.

Provider writes prepare a temporary file on the destination volume. The app verifies the source revision before replacement. It checks the playback gate again before it calls Foundation. [Foundation file replacement](https://developer.apple.com/documentation/foundation/filemanager/replaceitemat%28_%3Awithitemat%3Abackupitemname%3Aoptions%3A%29)

One host process exited after the first staging block. Recovery removed the partial payload and kept the original file and backup. A second process exited after the coordinated replacement. Recovery paused during playback. It restored the original bytes and kept the backup after playback stopped.

All 65 focused Swift tests and the iOS ARM64 syntax check passed. The host checks cover a pause and a source edit during staging. They also verify the file permissions after replacement. iPad provider access and replacement timing remain open. Evidence is in `TestBuilds/r994-yield-during-library-write/`.

#### Restore access to a selected file

The journal saves a bookmark while it holds the file picker’s security scope. It saves the bookmark before the first attempt to replace the file. Recovery resolves the bookmark without opening a picker. It checks the resolved path and current file revision before it restores the backup. [Apple’s file picker bookmark guidance](https://developer.apple.com/documentation/uikit/providing-access-to-directories)

On the Mac, atomic replacement made the original bookmark stale even when it still resolved to the selected path. Recovery accepts that path and checks the file revision. An unreadable bookmark or a path mismatch preserves the current file and its backup.

The restart probe exits after the coordinated write and before verification. A fresh process restores the original bytes from the journal. A second run damages the bookmark before recovery. The recovery reports the file as unavailable and keeps both the current file and the backup.

All 66 focused Swift tests passed. The test that resolves the bookmark to a different file verifies that both files keep their current bytes. The changed Swift sources pass the ARM64 iOS type check. The host tests simulate the file picker grant. Renewed access through the iPad provider remains open. Evidence is in `TestBuilds/r994-recovery-bookmarks/`.

### Verify new playlist members

A playlist update can add a track only after the last common snapshot links the same native ID and media identity. Both apps must still report that identity. The merger records a playlist-order conflict if a new member fails that check. Existing members can move, and the list keeps repeated occurrences.

Before a single-document replacement, staged validation checks that each new member resolves to a track in the current destination document. The destination must report a media identity. This catches proposals that bypass the merger.

Three invalid cases reproduced before the fix. The final checks cover both merge directions, a valid addition, repeated membership, rejection before replacement and provider recovery. All 52 focused Swift tests and the iOS ARM64 Swift parse passed. See `TestBuilds/r994-playlist-member-links/`.

### Merge independent cue and loop edits

When both apps report complete cue maps, the shared merge compares each slot with the last common state. A Hot Cue edit and a saved-loop edit in separate slots produce the same merged map for both apps. The merge also combines individual slot removals and independent additions from a confirmed empty state.

An absent slot in a complete map means the connector verified that the slot is empty. A partial read must report the cue map as unknown. A deliberate whole-map clear keeps its existing conflict behaviour. An edit and removal in the same slot produce a conflict and no cue write.

Three false conflicts reproduced on the previous source. All 57 focused Swift tests passed after the fix, including replay, rollback and provider access. The iOS ARM64 Swift parse passed. See `TestBuilds/r994-cue-slot-merges/`.

### Check requested edits before preparing a write

Track requests can change key, beat grid, Hot Cues and saved loops. Playlist
requests can change order and folder placement. The transaction rejects a
request with fields that belong to another record type before it opens the
provider file. A track edit also requires a non-empty media identity from
the current document before the adapter prepares replacement bytes.

The previous transaction replaced a disposable file in all five regression
cases. Three cases used an unknown, cleared or empty media identity. Two
mixed track and playlist fields so the adapter wrote part of the request.
The checks keep the original revision, staged read-back and recovery guards.

All five cases now leave the files unchanged and skip the adapter's write
preparation. The 60 focused Swift sync tests, the 79 vendor harness fixture
tests and the iOS ARM64 Swift parse passed. Vendor app read-back and provider
access still need qualification. Evidence is in
`TestBuilds/r994-external-write-preflight/`.

### Verify the restored bytes

The transaction reads the target after a rollback write and confirms its
original digest before it clears the pending entry. If the file still contains
the replacement bytes, a later idle pass can retry the restore. If it contains
a newer edit, recovery preserves that edit and reports the backup location.
Playback defers the read-back and leaves the journal pending.

Both read-back mismatches reproduced before the fix. All 62 focused Swift
tests passed on disposable local files, including recovery during playback.
The iOS ARM64 Swift parse passed. Vendor app read-back and iPad provider
access remain open. Logs are in `TestBuilds/r994-verify-library-rollback/`.

## R994 MP3 tag verification

Run this command on two disposable copies of the same MP3.

```sh
python3 tools/check_mp3_tag_update.py original.mp3 edited.mp3
```

The command compares every byte after the leading ID3v2 tag. It reports the encoded MPEG frame count, byte count and SHA-256 digest. The comparison includes the Xing or LAME frame and any trailing ID3v1 tag. The digest covers the encoded MPEG frames. The checker accepts standard leading ID3v2.3 or ID3v2.4 tags with zero header flags, as well as untagged MPEG Layer III files. Use the qualification record to track cases with other tag layouts. [ID3v2.4 structure](https://id3.org/id3v2.4.0-structure)

All seven focused tests passed. They include a changed audio byte, a changed gapless header byte, a changed trailing tag and a malformed input. Four generated MP3 pairs passed the byte comparison and produced identical decoded WAVs. A padding edit to a GenErik MP3 export also passed. On the variable-bitrate fixture, `afinfo` reported byte 547 as the audio offset. The first MPEG frame starts at byte 130 and contains the Xing header. The checker covered that frame and rejected a change inside it. Evidence is in `TestBuilds/r994-tag-proof.MpPq7o/`. [AudioFile data offset](https://developer.apple.com/documentation/audiotoolbox/kaudiofilepropertydataoffset)

Serato qualification still needs a disposable library with the exact app version, the fields it writes, the same track after restart and iPad provider access.

### Serato MP3 marker ownership

Use the GEOB descriptions to approve the binary fields that may change. Repeat the option for each field.

```sh
python3 tools/check_mp3_tag_update.py \
  --allow-geob 'Serato Markers2' --allow-geob 'Serato Markers_' original.mp3 edited.mp3
```

The check compares the protected ID3 frames in order and rejects duplicate GEOB descriptions.
It preserves the ID3 version when both copies have tags. It permits zero-filled padding changes.
Use this option for unflagged GEOB frames. An allowed frame must have an empty filename and the `application/octet-stream` media type.

The Serato DJ Pro 2.1.1 capture changed both named marker fields when it saved four loops.
The other five captured GEOB fields matched byte for byte. Both marker records had the same bounds and lock state for all four slots.
Only `Serato Markers2` held the loop name. [Published experiment](https://github.com/Holzhaus/serato-tags/blob/26cbdf2608711f9dbd3995f22faf16110f87dbcf/docs/writeup.md) · [Captured fields](https://github.com/Holzhaus/serato-tags/tree/26cbdf2608711f9dbd3995f22faf16110f87dbcf/data/id3)

Reconstructed ID3v2.3 copies used the captured blobs and their original MP3. The checker accepted the two-marker edit and preserved all 8,171 MPEG frames.
Apple's decoder produced 9,410,557 identical stereo PCM frames in each copy. Removing either required field from the allowlist rejects the edit.
Changing the unrelated title also fails. All 11 focused MP3 checks passed. Local receipts are in `TestBuilds/r994-serato-reference/`.

The source track is Perséphone's *Retro Funky (SUNDANCE remix)*, published under [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). The [tag captures](https://github.com/Holzhaus/serato-tags/tree/26cbdf2608711f9dbd3995f22faf16110f87dbcf) are by Jan Holthuis under CC BY-SA 4.0.
This is historical tag evidence. The current Serato version still requires a disposable library test and read-back of the same entries after restart.

### Disposable Serato saved-loop edit

The probe prepares two replacement GEOB payloads from the historical Serato DJ Pro 2.1.1 capture. It edits the bounds and lock state in both records. It edits the name in `Serato Markers2`. The probe requires a populated slot with matching bounds and lock state in both records. It preserves unrelated records and rejects missing or duplicate target slots. [Markers2 format](https://github.com/Holzhaus/serato-tags/blob/main/docs/serato_markers2.md) · [Legacy marker format](https://github.com/Holzhaus/serato-tags/blob/main/docs/serato_markers_.md)

```sh
python3 tools/prepare_serato_loop_probe.py TestBuilds/r994-serato-reference/saved-loops \
  --slot 3 --start-ms 11234 --end-ms 16321 --locked --name 'Écho repeat'
```

The slot number starts at zero. The command emits both payloads as Base64 JSON and reads the captured files without writing to them.

The disposable MP3 reconstruction used both payloads. An independent read recovered the new bounds, lock state and name in the same slot. The other marker records and ID3 frames kept their original bytes. All 8,171 MPEG frames and 9,410,557 decoded stereo frames matched the original. Six probe tests and 11 MP3 checker tests passed. The local evidence is in `TestBuilds/r994-serato-loop-edit/`.

This result covers the historical mirrored saved-loop format. The current Serato version still needs same-track read-back after restart, including Cue Loops and both beatgrid modes. Live writes remain subject to the vendor and iPad provider checks.

### Stage a saved-loop edit in a disposable MP3

Use a new output path in a local folder that supports hard links.

```sh
python3 tools/prepare_serato_loop_probe.py original.mp3 --output-mp3 staged.mp3 \
  --slot 3 --start-ms 11234 --end-ms 16321 --locked --name 'Écho repeat'
```

The tool checks both edited marker payloads, all protected ID3 frames and every byte after the leading tag. It creates the output only after those checks pass. It refuses to replace an existing file.

All 31 focused tests passed, including tag growth in ID3v2.3 and ID3v2.4. A staged copy from the historical capture preserved all 8,171 encoded MPEG frames. The read-back matched the requested loop and both synthetic database row IDs. Evidence is in `TestBuilds/r994-serato-loop-staging/`.

### Verify the saved loop after Serato restarts

Serato stores saved loops in the audio file. For a disposable track, keep closed copies
of `root.sqlite`, `master.sqlite` and the MP3 before the edit and after the restart.
Mirror the track's exact `asset.portable_id` path inside both capture folders. Record
the exact application version and check the loop in Serato after restart. [Serato looping](https://support.serato.com/hc/en-us/articles/226513188-Looping)

```sh
python3 tools/serato_loop_readback.py before restarted \
    --portable-id "$portable_id" --serato-version "$serato_version" \
    --slot 3 --start-ms 11234 --end-ms 16321 --locked --name 'Écho repeat'
```

The check requires the original record ID in each database. It checks the requested edit
in both mirrored MP3 marker tags and verifies every other marker and protected tag.
It compares the encoded audio byte for byte and includes file hashes in the report.
The SQLite capture comparator still reports other library changes, including crate order.

All 28 focused tests passed. The command verified both synthetic row IDs and preserved
all 8,171 encoded MPEG frames in the historical MP3 pair. It rejected a replacement row
with the same path and identical edited audio. Evidence is in `TestBuilds/r994-serato-loop-readback/`.
A current-version Serato restart and reverse-direction read-back remain open.

## R994 FLAC tag verification

Serato lists FLAC among its supported audio files. This read-only check compares two disposable native FLAC copies.
It reports the audio offsets, encoded byte count, SHA-256 digest and changed field names. [Serato supported file types](https://support.serato.com/hc/en-us/articles/204177974-Serato-DJ-Pro-Supported-File-Types)

Use the FLAC command-line tool to validate the audio in both copies. Name each Vorbis comment field that the test permits to change.
The example uses a synthetic `BPM` field. For a Serato capture, use the field names confirmed by that version of the app.

```sh
python3 tools/check_flac_tag_update.py --allow-field BPM original.flac edited.flac
```

The check compares the encoded audio after the metadata byte for byte. It permits padding changes and edits to the named comments.
It checks that other comments, the channel layout, STREAMINFO, artwork and other metadata blocks stay the same.
It rejects malformed metadata and layouts outside native FLAC. [FLAC specification](https://www.rfc-editor.org/rfc/rfc9639.html#name-file-level-metadata)

All seven FLAC checks and seven MP3 checks passed. The CLI accepted generated 16-bit 44.1 kHz and 24-bit 96 kHz copies edited with `metaflac` 1.5.0.
Both edits moved the audio offset by three bytes and preserved the encoded bytes and decoded samples.
The CLI rejected an unrelated artist edit and a re-encoded copy with the same decoded samples.
The proof files and receipts are in `TestBuilds/r994-flac-tag-proof/`.

Serato field ownership, same-entry read-back after restart and access through the iPad provider remain open.

## R994 M4A tag verification

Use two disposable copies of the same M4A file. Name each approved tag explicitly. This example uses a synthetic field.
Serato lists M4A and notes that supported codecs vary. [Serato supported file types](https://support.serato.com/hc/en-us/articles/204177974-Serato-DJ-Pro-Supported-File-Types)

```sh
python3 tools/check_m4a_tag_update.py \
  --allow-field='----:org.generikdj.fixture:Grid' original.m4a edited.m4a
```

The checker reads one local AAC or ALAC track with iTunes-style metadata and one media data atom.
It compares all media data byte for byte and checks the sample map relative to that atom.
This permits a change to the absolute chunk offsets when a tag edit moves the audio.
The codec setup, timing and unrelated metadata must match. Gapless and loudness tags are protected. [Apple chunk offset specification](https://developer.apple.com/documentation/quicktime-file-format/chunk_offset_atom)

This check requires unfragmented files with ordered, non-overlapping chunks and a single local data reference.
It supports `stsz` sample sizes and 32-bit or 64-bit chunk offsets. Decode both copies as part of qualification.

All eight M4A checks passed. A named tag edit moved the AAC media data from byte 4,096 to 4,183 and preserved all 23,692 encoded bytes.
Moving the edited ALAC movie atom behind the media data moved the audio to byte 2,984 and preserved all 233,504 encoded bytes.
Apple's `afconvert` produced identical 32-bit PCM before and after each edit. The checker rejected the AAC copy with stale chunk offsets.
The disposable fixtures and receipts are in `TestBuilds/r994-m4a-tag-proof/`.

Serato qualification still requires the actual fields written by a named version, the same library entry after restart and iPad provider access.

## Compare a rekordbox export

Run the comparison on a disposable collection. Match the test media paths in the expected XML and in the export.

1. Export the collection before the edit.
2. Make the test edit in a copy of the XML.
3. Import the edited copy into the disposable collection.
4. Restart rekordbox.
5. Export the collection again.
6. Compare the expected XML with the new export.

```sh
python3 tools/check_rekordbox_roundtrip.py expected.xml exported-after-restart.xml
```

The checker compares keys, grid markers, position marks, and the playlist tree. It resolves playlist references before comparing media paths. The exit code is 0 for a match, 1 for a difference, or 2 for an input error.

Seven host tests passed with synthetic XML. They cover track renumbering, both playlist reference formats, changed grid markers, cue clears, playlist order, and invalid input. The next check needs an installed copy of rekordbox and an export after restart. Automatic live-library writes remain open. [AlphaTheta XML format](https://cdn.rekordbox.com/files/20200410160904/xml_format_list.pdf).
