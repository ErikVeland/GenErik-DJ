# Serato Connector Implementation Plan

> **For agentic workers:** Use `superpowers:executing-plans` to implement this plan task by task. Use checkbox steps for tracking.

**Goal:** Sync supported fields with existing Serato DJ Pro records and crates through a verified iPad-accessible path.

**Architecture:** Use a separate adapter over the shared sync core. Qualify the live crate store and per-track metadata for the exact version. Compare `root.sqlite` and `master.sqlite` after restart before selecting a write path. Keep DatabaseV2 read-only.

**Tech Stack:** Swift 6, Foundation, shared `TDJCore` sync types and the iPad document picker.

**Spec:** [Full fidelity 2.0 design](../specs/2026-12-10-full-fidelity-2-0-design.md)

## Global Constraints

- Support only the exact Serato DJ Pro version range recorded by the disposable-library qualification.
- Keep the iPad as the product target.
- Preserve fields and files that the adapter does not own.
- Do not alter or re-encode audio sample payloads.
- Change Serato tag bytes only for approved fields that pass a same-entry round trip.
- Do not write the legacy DatabaseV2 file.
- Do not claim support unless the same existing Serato tracks and crates update in both directions after restart.

## Review Focus

- Serato documents Subcrates exports and a separate Library folder. Inspect both on the disposable test. Verify which SQLite file owns the record the current app reads. [SQLite qualification](../../coordination/external-library-sync-2.0.md#r994-serato-sqlite-qualification)
- Treat DatabaseV2 as legacy. Test that the writer never targets it.
- Preserve both the previous and Lucid beatgrid data. Qualify Fixed and Flexible grids, warp markers and deliberate clears on the exact version.
- Track metadata and performance cues may be stored in different places. Map each field from a real disposable record.
- Duplicate paths or missing external IDs can cause a wrong-track update. Reject ambiguous matches.
- Serato DJ for iOS documents account-based crate sync to desktop. This is a Serato-to-Serato path. It does not establish access for GenErik DJ or write-back of grids and cues to the same desktop track.
- Serato saves Hot Cues in the track file. Its iOS app writes BPM and key edits to audio files.
- Test only formats that can preserve and verify the encoded audio sample payload byte-for-byte. Do not re-encode audio.
- The shared transaction replaces one library document. Do not use it for per-track tag writes. Complete and qualify the durable multi-file journal, per-file revision checks, recovery and partial-failure handling before the adapter writer.

---

### Task 1: Qualify the current Serato formats and sync path

**Files:**
- Use: `docs/coordination/external-library-sync-2.0.md`
- Use: `tools/compare_serato_capture.py`
- Fixture: `Replica/Tests/TDJCoreTests/Fixtures/serato-current-library/`

**Interfaces:**
- Consumes: a disposable Serato DJ Pro library and the shared sync-core data model.
- Produces: exact app version, sanitised fixture, field map and two-way update receipt.

- [ ] **Step 1: Capture a disposable current library**
  - Include existing tracks, one nested crate, keys, Fixed and Flexible grids, Hot Cues, Cue Loops and saved loops.
  - Capture both SQLite databases, the related Subcrates and the audio tags before and after each native Serato edit.
  - Compare the closed SQLite copies and record which surviving row IDs, fields and track files change.
- [ ] **Step 2: Test both update directions**
  - Change a grid and cue from GenErik DJ, restart Serato and check the same entries.
  - Change a key and playlist position in Serato, then refresh GenErik DJ.
- [ ] **Step 3: Record version and field ownership**
  - Expected: each required field maps to an identified current file and both directions update the same entries.
  - If a field requires an undocumented or unsafe write, stop before implementation and return to the design gate.
- [ ] **Step 4: Commit the sanitised fixture and qualification receipt**

### Task 2: Read current Serato records

**Files:**
- Create: `Replica/Sources/TDJCore/SeratoLibraryAdapter.swift`
- Test: `Replica/Tests/TDJCoreTests/SeratoLibraryAdapterTests.swift`
- Fixture: `Replica/Tests/TDJCoreTests/Fixtures/serato-current-library/`

**Interfaces:**
- Consumes: shared adapter types and the exact fixture from Task 1.
- Produces: `SeratoLibraryAdapter.read(_:)` for qualified track, cue and crate records.

- [ ] **Step 1: Write failing reader tests**
  - Test `seratoReaderMapsExistingTrackIdentityAndCrateOrder`.
  - Test `seratoReaderMapsOnlyFieldsVerifiedByFixture`.
  - Test `seratoReaderRejectsAmbiguousTrackAndUnsupportedVersion`.
- [ ] **Step 2: Run the focused tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter SeratoLibraryAdapterTests`
Expected: FAIL because the adapter does not exist.

- [ ] **Step 3: Implement the bounded reader**
  - Read only current formats proven by Task 1.
  - Keep unrecognised files and fields unchanged.
- [ ] **Step 4: Run the focused tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter SeratoLibraryAdapterTests`
Expected: PASS.

- [ ] **Step 5: Commit**

### Task 3: Write verified Serato updates

**Files:**
- Modify: `Replica/Sources/TDJCore/SeratoLibraryAdapter.swift`
- Test: `Replica/Tests/TDJCoreTests/SeratoLibraryAdapterTests.swift`

**Interfaces:**
- Consumes: the shared write proposal and original files from Task 1.
- Produces: changes to only the identified existing records and fields.

- [ ] **Step 1: Write failing writer tests**
  - Test `seratoWriterUpdatesExistingTrackAndPreservesUnownedFiles`.
  - Test `seratoWriterNeverChangesDatabaseV2`.
  - Test stale revision and ambiguous identity reject the write.
- [ ] **Step 2: Run the focused tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter SeratoLibraryAdapterTests`
Expected: FAIL because the writer does not exist.

- [ ] **Step 3: Implement the writer**
  - Change only files and fields that Task 1 proves writable.
  - For metadata tags, prove byte-for-byte sample-payload preservation. Do not re-encode audio.
  - Never infer a cue or grid clear from an absent value.
- [ ] **Step 4: Run the focused tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter SeratoLibraryAdapterTests`
Expected: PASS.

- [ ] **Step 5: Repeat Task 1 on the app build**
  - Expected: the same Serato entries update after restart in both directions.
- [ ] **Step 6: Commit**

### Qualification helper for MP3 tag edits

**Files**

- `tools/check_mp3_tag_update.py` compares a disposable original and edited copy.
- `tools/test_mp3_tag_update.py` checks the comparison and rejects malformed input.

**Verification**

- [x] Check that inserting or resizing a leading ID3 tag preserves all later bytes.
- [x] Check that changing a sample byte, a gapless header byte or a trailing tag fails.
- [x] Run the check on generated constant and variable bitrate MP3 files.
- [x] Record the supported layouts and retain the disposable-library gate for Serato.
- [x] Compare both named cue and loop frames from the Serato DJ Pro 2.1.1 capture. Protect the other ID3 frames and encoded audio.
- [x] Prepare a disposable edit to one existing mirrored saved loop. Read back both marker records and verify identical encoded and decoded audio.
- [x] Check the expected saved-loop edit, protected tags, encoded audio and both database row IDs in one capture report. [Saved-loop read-back](../../coordination/external-library-sync-2.0.md#verify-the-saved-loop-after-serato-restarts)
- [x] Stage one saved-loop edit in a new MP3 copy. Verify protected ID3 frames and all bytes after the leading tag before creating the output. [Staging check](../../coordination/external-library-sync-2.0.md#stage-a-saved-loop-edit-in-a-disposable-mp3)
- [x] Pass the staged copy through the same-record read-back check. Exercise ID3v2.3, ID3v2.4, tag growth and refusal to replace an existing file.
- [ ] Recheck marker ownership and same-track read-back on the current Serato version.

See [R994 MP3 tag verification](../../coordination/external-library-sync-2.0.md#r994-mp3-tag-verification).

### Qualification helper for FLAC comment edits

- [x] Compare the encoded audio and preserve metadata outside the named fields.
- [x] Check edits that move the audio offset. Reject a changed audio frame, an unrelated comment and a re-encoded copy.
- [x] Verify generated 16-bit 44.1 kHz and 24-bit 96 kHz files with the FLAC decoder.
- [ ] Capture the FLAC fields that the qualified Serato version writes and verify the same library entry after restart.

See [R994 FLAC tag verification](../../coordination/external-library-sync-2.0.md#r994-flac-tag-verification).

### Qualification helper for M4A tag edits

- [x] Compare media data and the sample map across approved tag edits.
- [x] Check that stale chunk offsets, altered audio and edits to protected metadata fail.
- [x] Compare the decoded output of generated AAC and ALAC files before and after editing a named field.
- [ ] Verify the fields that the qualified Serato version writes and read back the same library entry after restart.

See [R994 M4A tag verification](../../coordination/external-library-sync-2.0.md#r994-m4a-tag-verification).
