# Traktor Pro Connector Implementation Plan

> **For agentic workers:** Use `superpowers:executing-plans` to implement this plan task by task. Use checkbox steps for tracking.

**Goal:** Add two-way sync with existing Traktor Pro collection entries for the qualified version range.

**Architecture:** Use a separate Traktor Pro adapter over the shared sync core. Keep the original Traktor DJ version 17 importer unchanged. Preserve the full NML document and defer writes while Traktor Pro may replace its collection on close.

**Tech Stack:** Swift 6, FoundationXML, shared `TDJCore` sync types and the iPad document picker.

**Spec:** [Full fidelity 2.0 design](../specs/2026-12-10-full-fidelity-2-0-design.md)

## Global Constraints

- Support only the exact Traktor Pro version range recorded by the disposable-library qualification.
- Keep the iPad as the product target.
- Preserve unknown NML entries, tags, playlists and settings.
- Do not write while Traktor Pro can replace the collection file on close.
- Do not claim support unless the same existing entries update in both directions after restart.

## Review Focus

- The current catalog accepts only NML version 17 with `PROGRAM="Traktor DJ"`. Test that Pro collections use the new adapter.
- NML entries can have duplicate or missing identities. Block ambiguous writes.
- A Pro app close can replace the NML file after staging. Detect the revision change and abort.
- Restoring Collection tags can overwrite newer file tags. Preserve unrelated tags and make recovery data before a write.
- Missing cue fields do not prove a deliberate clear. Keep unknown cues unchanged.

---

### Task 1: Capture and qualify a Traktor Pro collection

Three public version 20 samples establish the reference reader shape and a test of the [disposable capture comparison](../../coordination/external-library-sync-2.0.md#r994-traktor-pro-nml-qualification). Use `tools/compare_traktor_capture.py` to compare the captures in Steps 3 and 4. Exact-version vendor evidence remains open.

**Files:**
- Use: `Replica/Sources/TDJCore/TraktorNMLReferenceReader.swift`
- Record: `docs/coordination/external-library-sync-2.0.md`
- Fixture: `Replica/Tests/TDJCoreTests/Fixtures/traktor-pro-current.nml`

**Interfaces:**
- Consumes: a disposable collection produced by the exact Traktor Pro version under review.
- Produces: a sanitised fixture, version record, field mapping and confirmation that a tested update returns to the same entry after restart.

- [ ] **Step 1: Export or back up a disposable Traktor Pro collection**
  - Include existing tracks with grids, keys, Hot Cues, loops and an ordered playlist.
- [ ] **Step 2: Record the NML header and source fields**
  - Confirm `VERSION`, `PROGRAM`, stable track IDs and the storage of each required field.
  - Do not treat the current Traktor DJ version 17 fixture as a Pro fixture.
- [ ] **Step 3: Test the supported collection write path**
  - Update a grid and cue, close and reopen Traktor Pro, then inspect the same record.
  - Repeat one edit from Traktor Pro and import it into GenErik DJ.
  - Compare the original, staged and restarted captures. Keep the JSON report with each app read-back. [Read-back check](../../coordination/external-library-sync-2.0.md#check-a-staged-traktor-pro-edit-after-restart)
- [ ] **Step 4: Record the result and version**
  - Expected: both directions update the same records and preserve unrelated tags and playlist order.
  - If Traktor replaces the file or the record is detached, stop before the writer and return to the design gate.
- [ ] **Step 5: Commit the sanitised fixture and qualification receipt**

#### Verify an explicit cue or saved-loop clear or restore

- [x] In `tools/test_compare_traktor_capture.py`, test an explicit clear and restore on one existing track. Reject ambiguous slots, grid changes and missing read-back.
- [x] Run the focused Python tests and confirm that the new cases fail before implementation.
- [x] In `tools/compare_traktor_capture.py`, add `--clear-cue-index` and `--add-cue-index`. Verify that the selected `CUE_V2` is the only change on the track.
- [x] Run the focused tests. Replay a Hot Cue from the pinned Pro 4 capture and a synthetic saved loop in both directions. Keep the receipts and document the native restart requirement. [Fixture verification](../../coordination/external-library-sync-2.0.md#check-an-explicit-traktor-cue-or-loop-change)

### Task 2: Parse Traktor Pro without changing the Traktor DJ importer

**Files:**
- Create: `Replica/Sources/TDJCore/TraktorProNMLAdapter.swift`
- Test: `Replica/Tests/TDJCoreTests/TraktorProNMLAdapterTests.swift`
- Fixture: `Replica/Tests/TDJCoreTests/Fixtures/traktor-pro-current.nml`

**Interfaces:**
- Consumes: shared sync types and the qualified Pro fixture.
- Produces: `TraktorProNMLAdapter.read(_:)` with the fields from Task 1.

- [ ] **Step 1: Write failing reader tests**
  - Test `traktorProReaderMapsExistingIdentityGridKeyCuesAndPlaylists`.
  - Test `traktorProReaderRejectsUnsupportedVersionAndAmbiguousIdentity`.
  - Test unknown NML nodes remain available to the writer.
- [ ] **Step 2: Run the focused tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter TraktorProNMLAdapterTests`
Expected: FAIL because the Pro adapter does not exist.

- [ ] **Step 3: Implement the Pro reader**
  - Reuse the bounded `TraktorNMLReferenceReader` parser where its accepted structure matches the fixture.
  - Keep Pro version checks in the new adapter.
- [ ] **Step 4: Run the focused tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter TraktorProNMLAdapterTests`
Expected: PASS.

- [ ] **Step 5: Commit**

### Task 2a. Map linked tracks from the Pro 4 reference format

Use the pinned version 20 samples and keep this read path in qualification. Task 1 still governs in-app support and write-back.

- [x] Test exact record identity, verified media, fixed grid timing, key, cues and loops.
- [x] Reuse the bounded scan and keep the original NML bytes. Check the Pro header and reject ambiguous locations.
- [x] Map supported fields for reviewed track links. Keep unobserved or ambiguous fields unknown.
- [x] Run the focused Pro and original Traktor DJ reader tests. Merge into local `main`. Record the existing background-preparation test failures separately.

### Task 2b. Read a selected collection through saved provider access

Reuse the scoped read, bookmark and media check from the rekordbox path. Keep the connector in qualification while Task 1 remains open.

- [x] Test saved collection access, linked media, replaced records, changed audio and a pause during a media read.
- [x] Connect the Traktor Pro reader to the shared provider file access. Keep stale and revoked access visible.
- [x] Verify the focused Traktor Pro and rekordbox provider tests. Merge into local `main`.

### Task 2c. Review and save the first track links

Use an inspected collection revision and explicit record and media selections. Reuse the shared checkpoint rules for fields that agree. This step provides the setup logic for the qualification workflow.

- [x] Test that a reviewed link reopens after saving. Reject a changed collection, wrong or duplicate audio, and a second save.
- [x] Add `TraktorProLinkSetup` to inspect the collection, prepare the review and recheck it before saving.
- [x] Run the focused Traktor Pro, rekordbox and shared sync tests. Merge into local `main`.

### Task 2d. Open the qualification flow in Library & Preparation

Use the developer Settings area and the existing record picker and playback gate. Check reopened access with the saved bookmarks.

- [x] Test collection selection, review, save and reopen through the Settings controller.
- [x] Test missing media access and a busy deck through that controller.
- [x] Wire the Settings page and run the focused host checks.
- [x] Verify that [signed iPad build 333](../../testing/builds/333.json) includes the Settings page.

### Task 2e. Review and recall a saved loop

Reuse the cue comparison, local save and checkpoint read-back from rekordbox. Require explicit coverage for a disposable Traktor collection.

- [x] Test a reviewed memory loop from the linked NML through the local save and deck recall.
- [x] Reject a stale review and keep a slotted grid marker outside ordinary Hot Cue edits.
- [x] Open cue review from Traktor Pro links and verify the focused host checks.
- [x] Verify [signed iPad test build 334](../../testing/builds/334.json).

### Task 2f. Read linked playlist order

Use playlist UUIDs from the captured NML. Retain folder paths as evidence and verify every ordered media link before offering a playlist order.

- [x] Test UUIDs across a rename and move, repeated members, and unavailable or ambiguous track keys.
- [x] Map linked playlist order through the bounded reader and saved provider access.
- [x] Verify the focused tests and compare results with the pinned public captures.

### Task 2g. Link and review playlist order in Settings

Pair ordinary Traktor playlists with existing GenErik playlists. Reuse the shared comparison, local save and read-back. Check playlist order independently of folder placement.

- [x] Test stale pairing, explicit conflict choices and order read-back with the local folder intact.
- [x] Add the developer Settings controls and run the focused host checks.
- [x] Verify [signed iPad test build 335](../../testing/builds/335.json).

### Task 2h. Review linked track preparation in Settings

- [x] Compare and apply verified musical keys and fixed beat grids through the shared preparation workflow.
- [x] Check the save, the common checkpoint, stale exports and tracks on a deck. Leave multi-marker grids unverified. [Preparation evidence](../../coordination/external-library-sync-2.0.md#review-traktor-pro-keys-and-fixed-beat-grids)
- [x] Verify [signed iPad test build 339](../../testing/builds/339.json).

### Task 2i. Review linked flexible beat grids

- [x] Test exact marker frames, whole-beat spacing, the last tempo and incomplete records in `TraktorProNMLReaderTests`.
- [x] Map supported NML markers to `BeatGridMap`. Check each zone against the documented Traktor timing rules.
- [x] Apply the map through the existing Settings review. Check the saved grid, common checkpoint and unchanged collection bytes.
- [x] Run focused host checks and verify [signed iPad test build 341](../../testing/builds/341.json).
- [ ] Check a native flexible grid against the same track after Traktor restarts.

### Task 3: Write and verify Traktor Pro changes

**Files:**
- Modify: `Replica/Sources/TDJCore/TraktorProNMLAdapter.swift`
- Test: `Replica/Tests/TDJCoreTests/TraktorProNMLAdapterTests.swift`

**Interfaces:**
- Consumes: `ExternalLibraryWriteProposal` and the original NML bytes.
- Produces: an NML document that updates existing entries and preserves unowned fields.

- [ ] **Step 1: Write failing writer tests**
  - Test `traktorProWriterUpdatesExistingEntryWithoutDroppingUnknownNML`.
  - Test stale source revision, duplicate track IDs and unsupported field states reject or preserve safely.
- [ ] **Step 2: Run the focused tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter TraktorProNMLAdapterTests`
Expected: FAIL because the writer does not exist.

- [ ] **Step 3: Implement the writer**
  - Change only fields named by the proposal.
  - Preserve collection order, settings and unrelated tags.
- [ ] **Step 4: Run the focused tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter TraktorProNMLAdapterTests`
Expected: PASS.

- [ ] **Step 5: Repeat Task 1 on the app build**
  - Expected: the same Traktor Pro records update after restart in both directions.
- [ ] **Step 6: Commit**
