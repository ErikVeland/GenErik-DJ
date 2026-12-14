# rekordbox Connector Implementation Plan

> **For agentic workers:** Use `superpowers:executing-plans` to implement this plan task by task. Use checkbox steps for tracking.

**Goal:** Sync supported fields with existing rekordbox records through a verified iPad-accessible file path.

**Architecture:** Use the shared adapter and transaction interfaces from the sync-core plan. Parse and write the rekordbox XML document while preserving unknown nodes. A successful file rewrite is not enough. The same existing rekordbox entry must reflect the update after restart.

**Tech Stack:** Swift 6, FoundationXML, shared `TDJCore` sync types and the iPad document picker.

**Spec:** [Full fidelity 2.0 design](../specs/2026-12-10-full-fidelity-2-0-design.md)

## Global Constraints

- Support only the exact rekordbox version range recorded by the disposable-library qualification.
- Keep the iPad as the product target.
- Preserve unknown XML nodes and fields.
- Do not duplicate tracks or modify audio files.
- Do not claim support unless the same existing rekordbox entries update in both directions after restart.

## Review Focus

- XML may represent a Bridge import rather than the writable Collection. Verify which record changes after restart.
- `TrackID` may be missing or duplicated. Reject ambiguous matches.
- A field absent from XML may be unknown rather than cleared. Preserve it unless the format proves a deliberate clear.
- Playlist order and parent folders may be nested. Preserve both when an entry changes.
- The XML may change after a proposal is staged. Rely on the shared source-revision check before writing.

---

### Task 1: Qualify the vendor round trip

Use `tools/compare_rekordbox_db_capture.py` for paired authorised plaintext database snapshots and Collection XML exports. The [native capture evidence](../../coordination/external-library-sync-2.0.md#native-rekordbox-database-captures) shows why XML TrackID and desktop content ID need independent verification.

**Files:**
- Use: `docs/coordination/fixtures/rekordbox-roundtrip.xml`
- Record: `docs/coordination/external-library-sync-2.0.md`

**Interfaces:**
- Consumes: the shared sync-core adapter boundary, a disposable rekordbox collection and the synthetic XML fixture.
- Produces: exact tested rekordbox version, supported fields and a disposable-library round-trip receipt.

- [ ] **Step 1: Export a disposable library from the supported rekordbox version**
  - Include existing tracks, one playlist folder, a Hot Cue, a memory cue, a grid and a key.
  - If a database snapshot is available, use a read-only copy to compare native record IDs before and after import. Keep the XML test and app restart as the write-path check.
- [ ] **Step 2: Test the official XML import route**
  - Change one grid and one cue from GenErik DJ.
  - Import or refresh the XML, restart rekordbox and inspect the same existing record.
  - Repeat with a key and cue change from rekordbox back to GenErik DJ.
- [ ] **Step 3: Record the result and version**
  - Expected: both directions update the same entries, preserve unrelated metadata and do not create duplicates.
  - If the app only displays a detached Bridge library, stop before implementing the writer and return to the design gate.
- [ ] **Step 4: Commit the qualification receipt**

- [x] Stage one Hot Cue A move from an untouched disposable Collection export. Check the post-restart export for the cue, stable TrackIDs and unchanged fields before expanding coverage. [Single-cue procedure](../../testing/rekordbox-roundtrip.md#first-native-check-with-one-hot-cue)
- [x] Check the intended XML change and same-record native identity in a single receipt. Bind the expected export and both capture pairs by hash. [Read-back check](../../coordination/external-library-sync-2.0.md#compare-expected-rekordbox-read-back-and-native-identity)
- [x] Exercise replaced native IDs and UUIDs, ambiguous paths, mismatched exports and an ignored edit before using the receipt on a vendor capture.
- [x] Verify average BPM on the same native record before and after the expected change. Reject matching exports when the database value stays the same.
- [x] Verify Hot Cue and hot-loop positions on that native track and pad. Reject a changed export with a stale, missing or duplicate active cue.

### Task 2: Read and map rekordbox XML

**Files:**
- Create: `Replica/Sources/TDJCore/RekordboxXMLAdapter.swift`
- Test: `Replica/Tests/TDJCoreTests/RekordboxXMLAdapterTests.swift`
- Fixture: `Replica/Tests/TDJCoreTests/Fixtures/rekordbox-roundtrip.xml`

**Interfaces:**
- Consumes: `ExternalLibraryAdapter` and the shared snapshot types.
- Produces: `RekordboxXMLAdapter.read(_:)` mapping `TrackID`, media location, key, average BPM, tempo events, cue marks, memory loops, playlist order and folder placement.

- [ ] **Step 1: Write failing parser tests**
  - Test `rekordboxReaderMapsTrackIdentityGridCuesAndPlaylistOrder`.
  - Test `rekordboxReaderPreservesUnknownFieldsAndRejectsDuplicateTrackIDs`.
  - Test paths with escaped characters and absent optional fields.
- [ ] **Step 2: Run the focused parser tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter RekordboxXMLAdapterTests`
Expected: FAIL because the adapter does not exist.

- [ ] **Step 3: Implement the bounded XML reader**
  - Reuse the existing XML reader patterns in `TraktorNMLReferenceReader.swift`.
  - Keep exact source values needed for a safe round trip.
- [ ] **Step 4: Run the focused parser tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter RekordboxXMLAdapterTests`
Expected: PASS.

- [ ] **Step 5: Commit**

### Task 2a. Link existing playlists and folders

Use the existing saved export, verified identity report and shared collection file. Keep the controls in Library & Preparation.

- [x] Add a settings test for explicit playlist and folder pairs, agreement on repeated members, stale evidence and repeated save.
- [x] List available records with their current folder paths. Require an explicit selection from both libraries.
- [x] Check the selected export, report, local collection and saved links again before saving. Keep the last agreed track fields and record only verified playlist agreement.
- [x] Check the focused settings and sync tests. Merge the change into local `main`.

### Task 2b. Review and apply changes to linked GenErik playlists

Use the saved export, playlist identity report and shared collection writer.

- [x] Extend the settings test to cover an approved order change, an independent outgoing folder move, stale evidence and a conflict.
- [x] Show the proposed track order and destination folder. Keep conflicts and outgoing changes visible.
- [x] Re-read both libraries before applying the approved GenErik changes. Advance the checkpoint only after read-back.
- [x] Run the focused settings and sync checks. Merge into local `main`.

### Task 2c. Set up local playlist folders on iPad

Use the Playlists pane and the shared collection file writer.

- [x] Test nested folder creation, folder placement, concurrent playlist additions and stale placement selection.
- [x] Let the user create a folder and move the selected GenErik playlist between a folder and the root.
- [x] Keep the same playlist ID and membership through a move. Check the current placement and destination before saving.
- [x] Run the focused playlist and sync tests. Merge into local `main`.

### Task 2d. Accept a verified playlist conflict value

Use the existing **Use rekordbox value** confirmation for a single order or placement conflict.

- [x] Test stale selection, a deliberate clear, verification of current and incoming members, and preservation of other fields.
- [x] Offer the choice only when the current comparison proves that it can apply the value.
- [x] Recheck the choice before saving. Record only the selected field after read-back.
- [x] Run the focused playlist and settings checks. Merge into local `main`.

### Task 3: Write updates to existing rekordbox entries

**Files:**
- Modify: `Replica/Sources/TDJCore/RekordboxXMLAdapter.swift`
- Test: `Replica/Tests/TDJCoreTests/RekordboxXMLAdapterTests.swift`

**Interfaces:**
- Consumes: parsed snapshots and `ExternalLibraryWriteProposal` from the sync core.
- Produces: XML that changes only the approved existing entries and fields.

- [ ] **Step 1: Write failing writer tests**
  - Test `rekordboxWriterUpdatesExistingTrackWithoutAddingAnotherTrack`.
  - Test `rekordboxWriterPreservesUnknownNodesAndUnchangedMetadata`.
  - Test a stale revision and an ambiguous identity reject the write proposal.
- [ ] **Step 2: Run the focused writer tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter RekordboxXMLAdapterTests`
Expected: FAIL because the writer does not exist.

- [ ] **Step 3: Implement the writer**
  - Retain folder structure, playlist order and unowned fields.
  - Never create a new track as a fallback for an unmatched identity.
- [ ] **Step 4: Run the focused parser and writer tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter RekordboxXMLAdapterTests`
Expected: PASS.

- [ ] **Step 5: Commit**

### Task 4: Integrate the qualified file path

**Files:**
- Modify: `Replica/Sources/TDJInterface/ExternalLibrarySyncCoordinator.swift`
- Modify: `Replica/Sources/TDJInterface/ReplicaView.swift`
- Test: `Replica/Tests/TDJInterfaceTests/ExternalLibrarySyncCoordinatorTests.swift`

**Interfaces:**
- Consumes: the qualified XML adapter and shared file transaction.
- Produces: linked rekordbox XML refresh and write status under Library & Preparation.

- [ ] **Step 1: Add a failing document-provider integration test**
  - Test a selected XML file keeps its bookmark and refreshes only while playback is idle.
- [ ] **Step 2: Run the focused interface test**

Run: `swift test --package-path Replica -c release --no-parallel --filter ExternalLibrarySyncCoordinatorTests`
Expected: FAIL because the rekordbox adapter is not registered.

- [ ] **Step 3: Register the adapter and selected-file workflow**
  - Use the shared idle gate and file transaction.
  - Keep sync controls outside the live deck surface.
- [ ] **Step 4: Run the focused interface test**

Run: `swift test --package-path Replica -c release --no-parallel --filter ExternalLibrarySyncCoordinatorTests`
Expected: PASS.

- [ ] **Step 5: Repeat Task 1 on the app build**
  - Expected: the same rekordbox records update after restart in both directions.
- [ ] **Step 6: Commit**
