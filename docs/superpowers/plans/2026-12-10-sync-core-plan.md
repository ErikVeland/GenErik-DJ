# Shared Sync Core Implementation Plan

> **For agentic workers:** Use `superpowers:executing-plans` to implement this plan task by task. Use checkbox steps for tracking.

**Goal:** Add a safe, testable sync core that supports three-way updates without depending on a vendor format.

**Architecture:** Keep field mapping in connector adapters and merge decisions in `TDJCore`. Pass document bytes across an injected file-access boundary. Persist revision history and commit external writes through a coordinated, idle-gated transaction.

**Tech Stack:** Swift 6, Foundation, existing `WorkspaceStore`, `LibraryService`, Swift Testing and iOS file coordination APIs.

**Spec:** [Full fidelity 2.0 design](../specs/2026-12-10-full-fidelity-2-0-design.md)

## Global Constraints

- The active application target is iPadOS 17 or later. Do not add a companion target without a project-rule change.
- Sync work must defer while GenErik DJ plays, loads or records.
- Preserve manual edits, deliberate clears and fields that the connector does not support.
- A changed source revision invalidates a prepared write.
- Do not copy, move or rename audio files.
- Change tag bytes only for approved connector fields.
- Keep the encoded audio sample payload byte-for-byte identical. Do not re-encode audio.

## Review Focus

- Unknown and cleared fields have different meanings. Test that the merge never treats unknown as a clear.
- Duplicate external IDs are ambiguous. Test that the proposal contains no write for an ambiguous identity.
- A file provider may change the document between read and commit. Test that the transaction detects this and preserves the newer bytes.
- A user may cancel a sync during staging. Test that cancellation leaves the source document unchanged.
- Playback may start after the worker waits for idle. Test that the worker checks the performance gate before each read, stage and commit.

---

### Task 1: Define shared library snapshots and adapter boundary

**Files:**
- Create: `Replica/Sources/TDJCore/ExternalLibrarySync.swift`
- Test: `Replica/Tests/TDJCoreTests/ExternalLibrarySyncModelTests.swift`

**Interfaces:**
- Produce `ExternalLibraryKind` with `rekordbox`, `traktorPro` and `serato` cases.
- Produce `ExternalFieldState<Value>` with `unknown`, `cleared` and `value(Value)` cases.
- Produce `ExternalTrackIdentity`, `ExternalLibraryTrackSnapshot`, `ExternalLibraryPlaylistSnapshot` and `ExternalLibrarySnapshot`.
- Produce `ExternalLibraryReader` with `read(_ data: Data) throws -> ExternalLibrarySnapshot`.
- The snapshot carries library identity, source revision, exact external track IDs, media identity, key, beat grid, cues, ordered playlists and parent-folder identity.

- [x] **Step 1: Write failing model tests**
  - Test `externalFieldStateDistinguishesUnknownClearAndValue`.
  - Test `externalTrackIdentityIncludesLibraryAndNativeID`.
  - Assert that snapshots retain duplicate IDs so the merge layer can reject them.
- [x] **Step 2: Run the focused model tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter ExternalLibrarySyncModelTests`
Expected: FAIL because the shared types do not exist.

- [x] **Step 3: Implement the shared types**
  - Keep the types value-based, `Sendable` and independent of SwiftUI or file-system access.
  - Do not convert `unknown` to `cleared` during decoding or normalisation.
- [x] **Step 4: Run the focused model tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter ExternalLibrarySyncModelTests`
Expected: PASS.

- [x] **Step 5: Commit**

### Task 2: Build the three-way merge proposal

**Files:**
- Create: `Replica/Sources/TDJCore/ExternalLibrarySyncMerge.swift`
- Modify: `Replica/Sources/TDJCore/ExternalLibrarySync.swift`
- Test: `Replica/Tests/TDJCoreTests/ExternalLibrarySyncMergeTests.swift`

**Interfaces:**
- Produce `ExternalLibraryWriteProposal` with a local or external target, track or playlist identity, expected source revision and typed field updates.
- Produce `ExternalLibrarySyncConflict` with the item identity, field and base/local/external values.
- Produce `ExternalLibrarySyncProposal` with local and external revisions, writes and conflicts, returned by `ExternalLibrarySyncMerger.propose(base:local:external:) throws`.
- Produce `ExternalLibraryAdapter`, which composes the reader with `write(_:to:)` for external-target writes in a sync proposal.

- [x] **Step 1: Write failing merge tests**
  - Test independent local and external edits merge together.
  - Test simultaneous edits to one field produce a conflict.
  - Test an explicit clear transfers and an unknown field remains unchanged.
  - Test duplicate identities reject proposals and an unchanged replay produces no writes.
  - Test playlist order and folder edits merge independently.
  - Test an unknown media identity blocks writes for that track.
  - Test a changed field against an unknown value produces a conflict and no write.
- [x] **Step 2: Run the focused merge tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter ExternalLibrarySyncMergeTests`
Expected: FAIL because the merger does not exist.

- [x] **Step 3: Implement the pure merge proposal**
  - Do not persist state or call a vendor adapter from the merger.
  - Use the last common snapshot as the three-way merge base.
- [x] **Step 4: Run the focused merge tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter ExternalLibrarySyncMergeTests`
Expected: PASS.

- [x] **Step 5: Commit**

### Task 3: Persist revisions and coordinate external writes

**Files:**
- Create: `Replica/Sources/TDJCore/ExternalLibrarySyncStore.swift`
- Create: `Replica/Sources/TDJInterface/ExternalLibraryFileTransaction.swift`
- Modify: `Replica/Sources/TDJInterface/SecurityScopedFileAccess.swift`
- Test: `Replica/Tests/TDJCoreTests/ExternalLibrarySyncStoreTests.swift`
- Test: `Replica/Tests/TDJInterfaceTests/ExternalLibraryFileTransactionTests.swift`

**Interfaces:**
- Produce versioned `ExternalLibrarySyncState` storage keyed by library identity and native track ID.
- Produce an injected `ExternalLibraryFileAccess` contract for coordinated read, stage, commit and recovery operations.
- Produce `ExternalLibraryFileTransaction.commit(_:to:expectedRevision:checkWorkAllowed:) async throws -> ExternalLibraryRevision`.
- Provide a commit receipt for settings to expose the retained recovery copy without changing the revision-returning API.

- [x] **Step 1: Write failing state and transaction tests**
  - Test state reload after restart, idempotent replay and retained deliberate clears.
  - Test source revision change, cancellation, failed stage and failed read-back leave the original bytes unchanged.
  - Test a successful transaction creates recovery data before replacing the source.
- [x] **Step 2: Run the focused storage tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter ExternalLibrarySyncStoreTests`
Expected: FAIL because versioned sync state does not exist.

- [x] **Step 3: Implement state persistence and the injected transaction**
  - Use coordinated document access for provider URLs.
  - Re-read and compare the source revision immediately before commit.
  - Verify the committed document by reading it through the same adapter.
- [x] **Step 4: Run both focused test suites**

Run: `swift test --package-path Replica -c release --no-parallel --filter ExternalLibrarySyncStoreTests`
Expected: PASS, including restart, replay and deliberate-clear cases.

Run: `swift test --package-path Replica -c release --no-parallel --filter ExternalLibraryFileTransactionTests`
Expected: PASS, including cancellation, read-back and source-change cases.

- [x] **Step 5: Commit**

### Task 4: Add idle-gated sync orchestration

**Files:**
- Create: `Replica/Sources/TDJInterface/ExternalLibrarySyncCoordinator.swift`
- Test: `Replica/Tests/TDJInterfaceTests/ExternalLibrarySyncCoordinatorTests.swift`

The coordinator is an observable settings model. Bind it to `ReplicaModel` and add the file-picker flow with the first real connector. Do not show a disabled sync control before a connector can complete a validated round trip.

**Interfaces:**
- Produce `ExternalLibrarySyncCoordinator.sync(adapter:documentURL:) async` and expose progress, conflict and recovery status to settings.
- Use `WaveformWork.waitUntilIdle` and `WaveformWork.check` before each expensive or mutating operation.

- [x] **Step 1: Write failing orchestration tests**
  - Test sync waits while playback is active and resumes after idle.
  - Test cancellation before commit leaves the source unchanged.
  - Test conflicts reach the settings model and do not write automatically.
- [x] **Step 2: Run the focused orchestration tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter ExternalLibrarySyncCoordinatorTests`
Expected: FAIL because the model does not exist.

- [x] **Step 3: Implement the observable coordinator model**
  - Use `WaveformWork.waitUntilIdle` and `WaveformWork.check` around preparation and apply.
  - Expose conflicts, completion and any recovery URL to the settings layer.
  - Keep vendor file selection out of this generic task until a connector can complete a validated round trip.
- [x] **Step 4: Run the focused orchestration tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter ExternalLibrarySyncCoordinatorTests`
Expected: PASS.

- [x] **Step 5: Commit**

### Task 5: Add durable multi-file transactions

**Files:**
- Create: `Replica/Sources/TDJInterface/ExternalLibraryMultiFileTransaction.swift`
- Test: `Replica/Tests/TDJInterfaceTests/ExternalLibraryMultiFileTransactionTests.swift`

Reuse the existing coordinated revision guard for both replacement and rollback. Keep app-private recovery copies separate from the provider. The connector will qualify file identity and renewed access after restart.

**Interfaces:**
- Consume unique file URLs, expected revisions and replacement bytes. Reject duplicate URLs before staging.
- Store the transaction ID, target URL, source and proposed revisions, recovery URL and file state in a durable journal.
- Produce `ExternalLibraryMultiFileTransaction.apply(_:checkWorkAllowed:) async throws -> ExternalLibraryMultiFileReceipt` and `recoverPending(checkWorkAllowed:) async -> [ExternalLibraryRecoveryItem]`.
- List committed files and files that still need recovery in the receipt.
- Keep all recovery-copy paths visible after a partial failure.

- [x] **Step 1: Write failing transaction tests**
  - Test `multiFileTransactionValidatesEveryRevisionBeforeFirstCommit`.
  - Test `multiFileTransactionRestoresEarlierFilesAfterLaterCommitFailure`.
  - Test `multiFileTransactionRecoversAnUnacknowledgedReplacementAfterRestart`.
  - Test `multiFileTransactionKeepsExternalEditsAndRecoveryCopies`.
  - Test `multiFileTransactionRefusesToRestoreACorruptBackup`.
  - Check cancellation and the performance gate before each stage, commit and recovery operation.
- [x] **Step 2: Run the focused tests**

Run: `swift test --package-path Replica -c release --no-parallel --filter multiFileTransaction`
Expected: FAIL because the journalled transaction does not exist.

- [x] **Step 3: Implement the durable journal and recovery flow**
  - Validate all targets and revisions before you change a source.
  - Stage all replacement data and recovery copies before the first commit.
  - Save each state change atomically. A later launch must identify committed files.
  - On failure or restart, restore a target only when its current revision matches this transaction's proposed revision.
  - Keep the journal and recovery paths for each changed or failed target.
  - Check cancellation and `checkWorkAllowed` between file operations. Stop during playback, loading or recording.
  - Use one journal per batch. Record each attempt before the write. On restart, roll back attempted writes. Keep committed batches as recovery receipts.
- [x] **Step 4: Run the focused transaction suites**

Run: `swift test --package-path Replica -c release --no-parallel --filter multiFileTransaction`
Expected: PASS, including restart recovery and protection of external edits.

Run: `swift test --package-path Replica -c release --no-parallel --filter 'externalLibraryFileTransaction|coordinatedExternalLibraryFileAccess'`
Expected: PASS; the single-document transaction remains compatible.

The focused host runner and SwiftPM release run passed all 36 sync checks, including the nine new batch checks and the single-document cases. The two-process probe also passed. The release log is `TestBuilds/r994-batch-recovery.deTcFZ/green-package.log`.

- [x] **Step 5: Commit**

### Task 6: Verify the batch before reporting completion

- [x] Reproduce an external edit to an earlier target during a later replacement.
- [x] Verify every target again before marking the journal committed. Check the performance gate between reads.
- [x] Retain the batch recovery receipt in the coordinator when rollback leaves an unresolved target.
- [x] Run the transaction and coordinator tests. Verify that rollback preserves the external edit and restores the other file.

The three new tests failed before the fix. All 39 focused sync tests passed after the fix. See the Xcode SwiftPM logs in `TestBuilds/r994-batch-readback.Xcr73Y/`.

### Task 7: Validate staged single-document updates

- [x] Reproduce a transaction accepting a duplicate track, a new media link or an unrelated cue clear.
- [x] Reject conflicted proposals and verify that the staged document contains only the agreed changes before replacing the provider file.
- [x] Keep the existing coordinated rollback path and verify the saved bytes and adapter result. [Staged validation evidence](../../coordination/external-library-sync-2.0.md#r994-staged-single-document-validation)

### Task 8: Journal verified single-document updates

- [x] Reproduce rollback that starts while playback is active after a single-document write.
- [x] Use the shared journal for the verified single-document replacement. Keep the adapter and revision checks.
- [x] Verify that recovery defers, retains the backup and restores the original after a process restart and return to idle.
- [ ] Verify renewed file-provider access for each qualified connector. [Recovery evidence](../../coordination/external-library-sync-2.0.md#journalled-single-document-recovery)

### Task 9: Recheck the gate after file-provider waits

- [x] Reproduce the first read, replacement, rollback and cancellation crossing the provider wait.
- [x] Check the gate after provider access and inside the coordinated operations.
- [x] Check the gate between blocks during provider reads and source revision verification. [Read checkpoints](../../coordination/external-library-sync-2.0.md#pause-during-provider-reads)
- [x] Clear a denied replacement from the journal and retain any earlier write for recovery.
- [x] Run the focused sync and security-scope checks. All 48 Swift tests passed.
- [ ] Verify the result with the provider used by each qualified connector. [Host evidence](../../coordination/external-library-sync-2.0.md#playback-gate-at-the-provider-boundary)

### Task 10: Verify new playlist members

- [x] Require a common track link before the merge adds an ID to an existing destination playlist.
- [x] Reject a staged addition if the provider document has no matching track with a reported media identity.
- [x] Preserve the order and repeated occurrences of existing members. [Playlist link verification](../../coordination/external-library-sync-2.0.md#verify-new-playlist-members)

### Task 11: Merge independent cue and loop edits

- [x] Compare each slot with the last common state when both apps report complete cue maps.
- [x] Preserve known empty slots and record a conflict when edits disagree on the same slot.
- [x] Keep the existing conflict behaviour for unsupported values and whole-map clears. [Cue merge evidence](../../coordination/external-library-sync-2.0.md#merge-independent-cue-and-loop-edits)

### Task 12: Verify requested edits before staging

- [x] Reproduce writes for unverified tracks and requests that mix track and playlist fields.
- [x] Check the record type before opening the file. Require a reported media identity before preparing a track edit.
- [x] Confirm the five rejected edits leave the original files unchanged. Run the focused sync and recovery tests.
- [ ] Verify the same linked entry after a qualified vendor app restarts. [Preflight evidence](../../coordination/external-library-sync-2.0.md#check-requested-edits-before-preparing-a-write)
