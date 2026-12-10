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
- Do not copy, move, rename or rewrite audio files.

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

- [ ] **Step 5: Commit**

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

- [ ] **Step 5: Commit**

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
