# Disposable rekordbox round-trip harness

R994 extends the synthetic fixture from commit 9e638090e5bbc4541be5a77579aa2e1d07191e44 for issue #21. It generates two disposable WAVs, 16 XML cases and a manifest. It compares explicit exports from an existing disposable collection. Python 3.9 or later and its standard library are sufficient.

The independent tests exercise the generator, XML reader and comparison utility. They do not launch GenErik DJ or rekordbox. The Mac procedure below tests the installed rekordbox version. Neither result establishes automatic two-way application sync. The repository has no rekordbox application adapter.

## Safety boundary

The generator creates a new directory. It refuses an existing output path, including an empty directory. There is no overwrite or cleanup command.

All generated media and XML stay in that directory. The comparator reads exports placed in its exports subdirectory and creates new JSON reports in its reports subdirectory. It refuses symbolic links, paths outside the sandbox, modified generated fixtures, moved sandboxes and reused report filenames. It does not open a database, launch an application, watch folders, change preferences, send network requests or follow media references into another library.

Run the manual application checks in a separate disposable macOS user with an empty rekordbox collection. Keep cloud library sync, device sync, external DJ drives and shared databases disconnected. Do not select, restore, import or edit a live collection. A backup in the normal user account does not isolate the active collection.

## Prepare and run independent tests

From the repository root, paste this complete block into a shell. It runs the focused tests, generates a fresh sandbox and defines a comparison command for later manual exports. It does not launch rekordbox. In the disposable macOS user, use the generated path on that Mac. XML paths are absolute; do not import a sandbox generated on another machine or move it after generation.

~~~sh
rb_prepare() {
    python3 -m unittest discover -s tools -p test_rekordbox_roundtrip.py -v || return
    RB_SANDBOX="$(python3 tools/rekordbox_roundtrip.py prepare --output "$HOME/GenErik-rekordbox-$(date '+%Y%m%d-%H%M%S')-$$")" || return
    export RB_SANDBOX
    printf 'Disposable sandbox: %s\n' "$RB_SANDBOX"
    printf 'Cases: %s/CASES.md\n' "$RB_SANDBOX"
}
rb_compare() {
    python3 tools/rekordbox_roundtrip.py compare \
        --sandbox "$RB_SANDBOX" \
        --case "$1" \
        --actual "exports/$2.xml" \
        --before "exports/$3.xml"
}
rb_prepare
~~~

The prepare command prints only the new sandbox path. Without --output, it creates a fresh directory under the system temporary directory.

| Generated item | Purpose |
| --- | --- |
| audio/GenErik Sync/grid and cue.wav | Track 101: 32 seconds, stereo, 44.1 kHz, 16-bit PCM; quiet clicks follow its original 120/126 BPM grid. |
| audio/GenErik Sync/second + café #2 %.wav | Track 202: 32 seconds of the same PCM format, a different click pitch and a 128 BPM grid. The filename tests spaces, plus, Unicode, hash and percent characters. |
| xml/original.xml | Original fixture with only the two media locations changed. |
| xml/seed.xml | Extended baseline with Hot Cues, memory cues, both loop kinds, metadata and nested playlists. |
| xml/*.xml | Complete edited documents and final-state expectations. |
| CASES.md | Case inventory and exact edits. |
| .generik-rekordbox-sandbox.json | Source fixture commit, source/tool hashes, media hashes, case roles and unrun interoperability status. |
| exports/ | Destination for actual disposable application exports. Starts empty. |
| reports/ | Destination for new comparison reports. Starts empty. |

The generator does not copy music. Both WAVs are synthesised from numbers, have a peak below -26 dBFS and remain audible when mixed to mono. Their audio bytes are reproducible across repeated runs with the same Python implementation. The generated XML uses a new absolute path for each sandbox.

## Cases

Every case derives from seed independently, except original. Restore and verify seed before each case. Track 202 acts as the unchanged control in the forward edit and clear cases. The reverse-direction oracle deliberately edits track 202 instead.

| Case | Expected change |
| --- | --- |
| original | Preserve the original two tracks, two grid segments on track 101, Hot Cue A, memory loop and playlist order [202, 101]. Only media locations change. |
| seed | Keep those original fields. Add two distinct memory cues at 4.125 and 6.125 seconds, hot loop B at 12.125–14.125 seconds, metadata sentinels, preparation on track 202 and a nested control playlist. |
| grid-edit | Track 101: segment one at 0.375 seconds, 124 BPM, beat 2; segment two at 16.625 seconds, 130 BPM, beat 3. AverageBpm becomes 124. |
| cue-loop-edit | Track 101: Hot Cue A moves to 2.625 seconds; the first memory cue moves to 5.625; the memory loop becomes 8.625–11.125; hot loop B becomes 12.625–15.125. Names change as specified in the XML. The other memory cue stays at 6.125. |
| clear-hot-cue | Remove only Hot Cue A from track 101. |
| clear-memory-cue | Remove only the memory cue at 4.125 seconds. Retain the other memory cue and every loop. |
| clear-memory-loop | Remove only track 101's memory loop. |
| clear-hot-loop | Remove only hot loop B. |
| clear-all-marks | Remove all position marks from track 101. |
| clear-grid | Remove all TEMPO elements from track 101. Keep AverageBpm. |
| playlist-order | Change Two-way round trip to [101, 202]. Keep the control playlist. |
| playlist-clear | Empty Two-way round trip while retaining its name and folder. Keep the control playlist. |
| rekeyed | Change only source XML IDs to 1001/2002 and update references. Existing native IDs and media paths must survive import. |
| location-keys | Use KeyType=1 and URI playlist references instead of TrackID references. |
| combined-edit | Combine grid, cue/loop and playlist order edits. Change track 101's key to Dm. |
| rekordbox-edit | Reverse-direction oracle: track 202 gets a 0.500-second grid anchor at 130 BPM, beat 2; Hot Cue A at 3.250; memory loop at 16.500–19.500; key Gm. Reverse Two-way round trip. Make these edits in rekordbox; do not import this oracle. |

Omission of a cue, loop or grid is an expected final state. The XML format does not establish that omission deletes an existing record. The clear cases exist to measure that behaviour.

## What the comparator checks

Fixture IDs 101/202 are source IDs. They need not become native rekordbox IDs. The comparator matches the two tracks by their decoded, normalised local media paths, then requires each native ID from the before export to survive in the actual export. Capture the before export before importing any XML. Otherwise, an import that deletes and recreates an entry can escape the intended identity check.

The comparison checks:

- Exactly the same two media paths in expected, before and actual; no extra or missing collection tracks.
- Unique collection IDs and canonical media paths before constructing lookup maps.
- Native ID continuity per path. Titles and filenames alone are never identity fallbacks.
- All grid segments, including start, BPM, meter and bar beat, plus AverageBpm.
- Hot Cue names, slots and positions; memory cue names and positions; both hot and memory loop starts and ends. Multiple memory marks may share Num=-1. They remain separate entries.
- Exact cue/loop multiplicity. Mark element order is not significant.
- Selective and complete clears, with control data retained.
- Playlist folder paths, playlist names, empty playlist survival, ordered members and repeated membership. Both KeyType values are resolved against collection tracks.
- Name, Artist, Album, Comments, Tonality and Rating sentinels. Changes to these fields fail. Volatile and derived track attributes, including DateAdded, PlayCount and encoding statistics, are outside the comparison contract.
- Collection, folder and playlist counts, valid references, nonnegative finite positions, positive grid BPM, meter/beat consistency, valid loops and unique hot slots.
- Generated audio and fixture hashes. A tag write to a WAV also changes its whole-file hash and stops comparison. Preserve that result as a media mutation; the tool does not repair it.

Formatting, XML attribute order and collection track order do not affect equality. Unicode path composition is normalised to NFC. Percent escapes are decoded once; a plus sign remains a plus sign. Case, distinct paths and literal percent characters remain significant. Remote URLs and malformed local URLs fail.

The default absolute tolerances are 1 ms for positions and 0.01 BPM. Names, types, slots, meter, bar beat, native IDs and playlist order are exact. Optional --time-tolerance-ms and --bpm-tolerance flags are bounded at 10 ms and 0.1 BPM. A run with a wider tolerance qualifies only that recorded tolerance. Musical key aliases and extra native position marks are not silently discarded.

Each report records the case, comparison scope, tolerances, input hashes and generator/comparator hashes. Each XML hash comes from the exact bytes parsed, even if an export file changes later. Stop application export activity before comparing, and retain the files that match the report hashes.

Exit code 0 means all specified XML checks passed. Exit code 1 means a semantic or structural difference; the report contains expected and actual values. Exit code 2 means an input, integrity or command error, including malformed XML. An input error does not produce a passing report. Save its terminal output with the run evidence.

## First native check with one Hot Cue

Use the disposable macOS profile on the Mac that will run rekordbox. Generate the sandbox there. Record the exact rekordbox version and build. Keep cloud sync and DJ media disconnected.

1. Import only the two generated WAVs into the empty native Collection.
2. Add an ordinary Hot Cue on pad A of one track.
3. Export the Collection to `exports/before.xml` in the sandbox.
4. Find that track's `TrackID` in the export.
5. Stage the edit. Substitute the exported track ID and a new cue position in milliseconds.

~~~sh
python3 tools/rekordbox_roundtrip.py hot-cue-probe \
    --sandbox "$RB_SANDBOX" --before exports/before.xml --track-id 901 --position-ms 2625
~~~

The command writes `xml/hot-cue-probe.xml` with one changed value. It retains the Collection IDs, playlists, grids and other marks from the native export. It requires both fixture tracks and a cue position that differs by more than 1 ms.

1. Select the staged XML as the imported library and refresh the XML browser.
2. In **rekordbox xml → All Tracks**, drag the edited track to **Collection**. Record any prompt or refusal. [rekordbox 7.3.0 manual, XML tracks](https://cdn.rekordbox.com/files/20261125175011/rekordbox7.3.0_manual_EN.pdf#page=19)
3. Quit and reopen rekordbox.
4. Check pad A in the native Collection, then export it to `exports/after.xml`.
5. Repeat the same command with `--actual exports/after.xml`.

Retain the receipt and the observation after restart. The comparison checks the application version, TrackIDs, audio inventory, cue movement and existing fields. Keep a failed comparison if the XML browser changes but the Collection cue stays at its original position. Use the native database check below when an authorised plaintext capture is available. Run the broader cases after this path is established. The reverse edit back into GenErik DJ and writable iPad access each need their own evidence.

## Mac interoperability procedure

### 1. Isolate the application

Use the disposable macOS user described above. Record the exact macOS version, rekordbox version/build, mode and relevant settings. Confirm that the collection is empty and its database is local to this disposable user.

Disable Auto Analysis and automatic cue creation in this profile. Enable Preferences > Advanced > Database > rekordbox xml > Export BeatGrid information. Enable the rekordbox xml browser under Preferences > View > Layout when necessary. These settings prevent automatic analysis from replacing the supplied grid and ensure that an export contains grid data.

The manual describes the XML browser separately from Collection. Selecting an XML file as Imported Library stages it in that browser. It does not by itself establish a persistent update.

### 2. Capture the identities of existing entries

Add only the two generated WAVs directly to Collection before importing fixture XML. To ensure both entries appear in the exported playlists, create these disposable folders and playlists using the existing entries:

| Playlist path | Ordered media |
| --- | --- |
| Sync Fixtures / Two-way round trip | second + café #2 %.wav, then grid and cue.wav |
| Sync Fixtures / Keep & Check / Control order | grid and cue.wav, then second + café #2 %.wav |

Use File > Library > Export Collection in xml format and save exports/pre-import.xml in the sandbox. Keep this file. It records the tracks' native IDs and the existing playlist names, hierarchy and membership before the XML import. The format does not provide persistent playlist IDs.

### 3. Qualify the baseline

Select xml/seed.xml as the imported XML library. Refresh the XML browser. Import the tracks into Collection using the installed version's documented import action. Import the two playlists into their matching folders. Record the exact actions and every replacement or merge prompt choice.

Do not delete and recreate tracks or playlists to make the comparison pass. Do not remove duplicates before recording the export. A duplicate playlist with a suffix is also a failure.

Quit rekordbox fully, reopen it in the same disposable profile, inspect the persistent Collection entries and export exports/seed-after-restart.xml. Run rb_compare seed seed-after-restart pre-import.

The baseline must pass before a later case can be called qualified. If a field does not survive, preserve the export and report. Record the field as failed or unsupported for that app version. A separately recorded manual baseline can help investigate another field, but it does not turn the XML import baseline into a pass.

### 4. Apply each forward edit and replay it

Restore seed using the same supported application workflow. Restart, export to a new filename and compare the restored seed against pre-import.xml. Require that result to pass.

For grid-edit, select xml/grid-edit.xml, refresh the XML browser and apply the import to the existing entries. Keep all media in place. Quit and restart rekordbox, then export exports/grid-edit-after-restart.xml. Run rb_compare grid-edit grid-edit-after-restart pre-import.

Apply the same grid-edit import a second time. Quit and restart again, then export exports/grid-edit-replay.xml. Run rb_compare grid-edit grid-edit-replay grid-edit-after-restart. Require both comparisons to pass. The replay comparison tests the expected final state again and requires the first export's native IDs to survive.

Repeat this sequence for cue-loop-edit, every clear case, playlist-order, playlist-clear, rekeyed, location-keys and combined-edit. Use new export filenames and the matching case name. Each new case starts from a verified seed. Repeat the seed import itself to test baseline replay.

The original case is available as a minimal separate probe. Its expected playlist tree lacks the added nested control playlist, so do not compare it with an extended seed collection and expect equality.

If the application ignores an XML clear or has no supported grid-clear operation, record failed or unsupported. Preserve the original and resulting exports. Do not edit a native database, audio tags or exported evidence to simulate success.

### 5. Test changes made inside rekordbox

Restore and verify seed. Make the changes listed for rekordbox-edit directly in the existing Collection entries and playlist. Do not import xml/rekordbox-edit.xml. That file is only the expected export.

Quit and restart, then export exports/rekordbox-edit-after-restart.xml. Run rb_compare rekordbox-edit rekordbox-edit-after-restart pre-import. Restart and export a second time without further edits. Compare that second export with the same oracle and the first export's identities.

For reverse clears, restore seed between cases, remove the specified mark or playlist members inside rekordbox, restart and export. Compare with the matching clear case. Check Hot Cues and memory marks in their separate application views.

This establishes what the installed rekordbox version reads back after its own edits. Importing those changes into GenErik DJ and writing them back through a production adapter remain separate work.

### Check native track identity, tempo and Hot Cues

1. Export the Collection XML from the disposable library before the edit.
2. Close rekordbox and save an authorised plaintext database capture from the same library state.
3. Keep the expected final XML for the edit under test.
4. After the edit and restart, check the same track in the application.
5. Save the second closed database capture and the matching Collection XML export.
6. Run the comparison on the five files.

```sh
python3 tools/compare_rekordbox_db_capture.py before.sqlite after.sqlite \
  --before-xml before.xml --after-xml after.xml \
  --expected-xml expected.xml > readback.json
```

Check `restart_readback.status` in the report. A pass requires the same reported rekordbox version, the intended export values and stable native track links. Each exported track must map by media path to the same native content ID and unique UUID. The native track inventory must also stay the same.

For an average BPM edit, the command checks `djmdContent.BPM` in both captures. The native value must change and agree with the original and expected XML values within 0.01 BPM. The command exits with status 1 if a check fails and retains the comparison report. [XML format](https://cdn.rekordbox.com/files/20200410160904/xml_format_list.pdf)

For any added, moved or cleared Hot Cue in pads A–P, the command checks the corresponding active `djmdCue` row on the linked track. Both captured positions must agree with the XML within 1 ms. The check includes the end of a hot loop and requires a cleared slot to have no active row. Missing cue fields, duplicate active rows or a cue on the wrong track or pad fail the check. `native_hotcue_slots` counts the changed pads in the receipt. This check covers native positions. Check cue names and memory marks in the Collection and the XML export. [Desktop cue fields](https://pyrekordbox.readthedocs.io/en/latest/formats/db6.html#djmdcue-columns) · [Measured pad mapping](https://github.com/shadowroommusic/rekordbox-serato-bridge/blob/main/docs/internals.md#rekordbox-cue-model-measured-2026-09-14-16-control-cues--xml-export-cross-check)

Keep the application version and the observation after restart with the receipt. Use the beatgrid and playlist checks for native evidence on those fields. Repeat the procedure with the before and after captures from the reverse edit. [Vendor qualification](../coordination/external-library-sync-2.0.md#compare-expected-rekordbox-read-back-and-native-identity)

### Check native playlist identity

1. Take a closed plaintext database capture and an XML export from the same disposable library state.
2. Move an existing playlist or change its track order in rekordbox.
3. Restart rekordbox and check the playlist in the application.
4. Take the second capture and export from that state.
5. Compare the captures.

```sh
python3 tools/compare_rekordbox_db_capture.py before.sqlite after.sqlite \
  --before-xml before.xml --after-xml after.xml > native-report.json
```

Check the playlist in `native_playlists`. Require `identity` to be `same`. Check the expected change to `folder_placement` or `member_order`. Check that both XML reports list the same native playlist ID. Record unpaired, ambiguous and unverified entries in the observation record. [Native playlist comparison](../coordination/external-library-sync-2.0.md#native-playlist-identity-and-order)

Extract the verified identity entries for `after.xml` when preparing a reader check.

```sh
python3 -c 'import json, sys; json.dump(json.load(sys.stdin)["after_xml"]["playlist_identities"], sys.stdout)' \
  < native-report.json > playlist-identities.json
```

Keep `playlist-identities.json` with the exact `after.xml` export. Use the pair from the same disposable library state. Prepare a new report if you export the library again.

1. Open **Library & Preparation** in the developer settings.
2. Open **Review changes** for the saved export.
3. Select **Link playlists and folders**.
4. Choose the playlist identity report for the saved export.
5. Select the record type and the existing record in each library.
6. Check the two paths before you select **Save link**.

If the playlist has a parent folder, link the two parent folders first to record matching placement. Use previously linked audio tracks to record matching member order. Record the selected pairs and the fields that agree.

### Create local playlist folders on iPad

1. Open **Playlists** in the library browser.
2. Open **Playlist folders** and choose **New folder**.
3. Enter the folder name.
4. Select **Root** or an existing parent folder.
5. Select **Create**.

To move an existing GenErik playlist, select it in **Playlists**. Open **Playlist folders** and choose **Move selected playlist**. Select the destination folder or **Root**, then select **Move**.

### Review linked playlist changes

1. Open **Review changes** for the saved export.
2. Select **Review playlist changes**.
3. Choose the report that matches the saved export.
4. Check the proposed order and folder paths.
5. Select **Apply to GenErik** for the reviewed local changes.
6. Compare again to check the saved changes and any pending rekordbox changes.

If both libraries already agree, use **Record matching playlist fields** when it appears. If the destination folder has no link, link it before you compare again.

To resolve a conflict, check **Last agreed**, **GenErik** and **rekordbox**. Select **Use rekordbox value** for the field you want to change. Confirm the choice, then compare again to check the remaining changes.

### 6. Record the result

Keep pre-import.xml, all raw exports, all reports and a short observation record together. Record:

- macOS and rekordbox versions, app mode, analysis/export settings and confirmation of the disposable profile.
- Case, direction, exact import or edit action and prompt choices.
- Whether the application fully restarted before each export.
- First application, replay and restoration results, including every failure.
- Exact export and report filenames; native IDs; collection and playlist counts.
- Unsupported fields, observed rounding, metadata changes and media integrity errors.

Use passed, failed, unsupported or not run per case and direction. Do not aggregate not run or unsupported into a pass. The generated manifest remains marked not_run because the generator cannot attest to application execution. Reports describe XML comparisons only; the observation record supplies the manual context.

## Independent verification and remaining gates

The focused unittest command runs on Linux or macOS without either DJ application. It checks known fixture values, generated PCM, semantic equivalence, expected failure mutations, numeric boundaries, replay comparison, identity continuity, filesystem isolation, integrity checks and CLI exit codes. Simulated native exports in those tests are test doubles.

This change does not implement a rekordbox adapter or qualify automatic collection updates. Conflict resolution, last-common-revision storage, offline merges, moved-file relinking, transaction recovery, performance deferral during playback/loading/recording and end-to-end application sync remain open under issue #21. The comparator rejects changed media paths; it does not invent a relink.

The [saved verification record](rekordbox-roundtrip-verification.json) binds the independent results to the base commit and the tested tool/test hashes. No Mac interoperability result is included.

## Sources

- GenErik DJ issue #21 — https://github.com/ErikVeland/GenErik-DJ/issues/21
- Original fixture commit — https://github.com/ErikVeland/GenErik-DJ/commit/9e638090e5bbc4541be5a77579aa2e1d07191e44
- AlphaTheta developer page — https://rekordbox.com/en/support/developer/
- XML playlist specification — https://cdn.rekordbox.com/files/20200410160904/xml_format_list.pdf
- rekordbox 7.3.0 manual, printed pages 14, 19, 46, 247 and 254 — https://cdn.rekordbox.com/files/20261125175011/rekordbox7.3.0_manual_EN.pdf

The three AlphaTheta URLs and both GitHub resources were retrieved on 10 December 2026. The format documents field representation. The manual documents import/export actions and settings. Neither promises replacement or deletion semantics for existing entries; those are the measured interoperability gates above.
