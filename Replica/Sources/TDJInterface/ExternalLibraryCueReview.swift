import Foundation
import TDJCore
import os

enum ExternalLibraryCueReviewError: LocalizedError, Equatable {
    case savedStateUnavailable, staleReview, unresolvedConflicts, conflictValueUnavailable

    var errorDescription: String? {
        switch self {
        case .savedStateUnavailable: "Select a saved library link."
        case .staleReview: "The cue review is out of date. Compare the libraries again."
        case .unresolvedConflicts: "Resolve the cue conflicts before applying the review."
        case .conflictValueUnavailable: "Select a conflict with a verified library value."
        }
    }
}

struct ExternalLibraryCueCoverage: Sendable, Equatable {
    var hotCues = false
    var memoryMarks = false
    var includesCues: Bool { hotCues || memoryMarks }
}

typealias ExternalLibraryCueRead =
    @Sendable (
        ExternalLibrarySyncState, LibrarySnapshot, ExternalLibraryCueCoverage, @escaping ExternalLibrarySyncCheck
    ) async throws -> ExternalLibrarySnapshot

struct ExternalLibraryCueReview: Sendable {
    let proposal: ExternalLibrarySyncProposal
    var kind: ExternalLibraryKind { state.kind }
    var trackLinks: [ExternalLibraryTrackLink] { state.trackLinks }
    fileprivate let store: ExternalLibrarySyncStore
    fileprivate let state: ExternalLibrarySyncState
    fileprivate let adapter: ExternalLibraryLocalCueSync
    fileprivate let coverage: ExternalLibraryCueCoverage
}

extension ReplicaModel {
    private static let cueReviewWork = BackgroundFileWork(label: "org.generikdj.external-library-cue-review")

    func reviewSavedExternalLibraryCues(
        kind: ExternalLibraryKind, libraryID: String, in store: ExternalLibrarySyncStore,
        coverage: ExternalLibraryCueCoverage, readExternal: @escaping ExternalLibraryCueRead,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws -> ExternalLibraryCueReview {
        let core = playback.core
        let check: ExternalLibrarySyncCheck = {
            try WaveformWork.check(core)
            try checkWorkAllowed()
        }
        try check()
        let (state, adapter) = try await Self.cueReviewWork.run {
            Result {
                try check()
                guard let state = try store.load(kind: kind, libraryID: libraryID) else {
                    throw ExternalLibraryCueReviewError.savedStateUnavailable
                }
                return (state, try ExternalLibraryLocalCueSync(state: state))
            }
        }.get()
        try check()
        let librarySource = libraryReadSource()
        let performanceSource = BackgroundOwnedValue(performance)
        let external = try await readExternal(state, librarySource.withValue { $0 }, coverage, check)

        let proposal = try await Self.cueReviewWork.run {
            librarySource.withValue { library in
                performanceSource.withValue { performance in
                    Result {
                        try adapter.compare(
                            with: external, library: library, performance: performance,
                            includeHotCues: coverage.hotCues,
                            includeMemoryMarks: coverage.memoryMarks, checkWorkAllowed: check)
                    }
                }
            }
        }.get()
        try check()
        return .init(proposal: proposal, store: store, state: state, adapter: adapter, coverage: coverage)
    }

    /// Apply the reviewed local changes after checking the saved state and sources again.
    func applyReviewedExternalLibraryCues(
        _ review: ExternalLibraryCueReview, acceptingConflict index: Int? = nil,
        readExternal: @escaping ExternalLibraryCueRead,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws {
        guard index != nil || review.proposal.conflicts.isEmpty else {
            throw ExternalLibraryCueReviewError.unresolvedConflicts
        }
        guard review.coverage.includesCues else { return }
        let current = try await reviewSavedExternalLibraryCues(
            kind: review.kind, libraryID: review.state.libraryID, in: review.store,
            coverage: review.coverage, readExternal: readExternal,
            checkWorkAllowed: checkWorkAllowed)
        let proposal = try await Self.cueReviewWork.run {
            Result {
                guard current.state == review.state, current.proposal == review.proposal else {
                    throw ExternalLibraryCueReviewError.staleReview
                }
                guard let index else { return current.proposal }
                guard let resolved = current.proposal.acceptingExternalConflict(at: index) else {
                    throw ExternalLibraryCueReviewError.conflictValueUnavailable
                }
                return resolved
            }
        }.get()
        try await applyReviewedLocalCueEdits(
            proposal, using: current.adapter, checkWorkAllowed: checkWorkAllowed)
        await performancePersistence.flush()
        try await saveConfirmedCueCheckpoint(
            current, applied: proposal, readExternal: readExternal, checkWorkAllowed: checkWorkAllowed)
    }

    private func saveConfirmedCueCheckpoint(
        _ review: ExternalLibraryCueReview, applied proposal: ExternalLibrarySyncProposal,
        readExternal: @escaping ExternalLibraryCueRead,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws {
        let core = playback.core
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let check: ExternalLibrarySyncCheck = {
            if cancelled.withLock({ $0 }) { throw CancellationError() }
            try WaveformWork.check(core)
            try checkWorkAllowed()
        }
        try check()
        let generation = localCueInputGeneration
        let librarySource = libraryReadSource()
        let external = try await readExternal(review.state, librarySource.withValue { $0 }, review.coverage, check)
        try check()
        guard external.sourceRevision == proposal.externalRevision, generation == localCueInputGeneration else {
            throw ExternalLibraryCueReviewError.staleReview
        }

        let url = store.root.appendingPathComponent("performance.json")
        let outcome: Result<Void, any Error> = await withTaskCancellationHandler {
            await Self.cueReviewWork.run {
                librarySource.withValue { library in
                    Result {
                        try check()
                        guard FileManager.default.fileExists(atPath: url.path) else {
                            if proposal.writes.contains(where: { $0.target == .local }) {
                                throw ExternalLibraryLocalCueSyncError.unverifiedSave
                            }
                            return
                        }
                        guard let saved = try? PerformancePreparation.loadExisting(from: url) else {
                            throw ExternalLibraryLocalCueSyncError.unverifiedSave
                        }
                        let checkpoint = try review.adapter.confirmedCheckpoint(
                            for: proposal, external: external, library: library, savedPerformance: saved,
                            includeHotCues: review.coverage.hotCues,
                            includeMemoryMarks: review.coverage.memoryMarks,
                            checkWorkAllowed: check)
                        guard checkpoint != review.state else { return }
                        try review.store.save(checkpoint, replacing: review.state, checkWorkAllowed: check)
                    }
                }
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
        do { try outcome.get() } catch ExternalLibrarySyncStoreError.staleState {
            throw ExternalLibraryCueReviewError.staleReview
        }
    }
}
