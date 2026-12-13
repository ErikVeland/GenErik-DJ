import Foundation
import TDJCore
import os

enum RekordboxCueReviewError: LocalizedError, Equatable {
    case savedStateUnavailable, staleReview, unresolvedConflicts, conflictValueUnavailable

    var errorDescription: String? {
        switch self {
        case .savedStateUnavailable: "Select a saved rekordbox library."
        case .staleReview: "The cue review is out of date. Compare the libraries again."
        case .unresolvedConflicts: "Resolve the cue conflicts before applying the review."
        case .conflictValueUnavailable: "Select a conflict with a verified rekordbox value."
        }
    }
}

struct RekordboxCueReview: Sendable {
    let proposal: ExternalLibrarySyncProposal
    var trackLinks: [ExternalLibraryTrackLink] { state.trackLinks }
    fileprivate let store: ExternalLibrarySyncStore
    fileprivate let state: ExternalLibrarySyncState
    fileprivate let adapter: ExternalLibraryLocalCueSync
    fileprivate let completeHotCueExport: Bool
    fileprivate let completeMemoryMarkExport: Bool
}

extension ReplicaModel {
    private static let rekordboxCueWork = BackgroundFileWork(label: "org.generikdj.rekordbox-cue-review")

    func reviewSavedRekordboxCues(
        libraryID: String, in store: ExternalLibrarySyncStore, using reader: RekordboxProviderReader = .init(),
        completeHotCueExport: Bool = false, completeMemoryMarkExport: Bool = false,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws -> RekordboxCueReview {
        let core = playback.core
        let check: ExternalLibrarySyncCheck = {
            try WaveformWork.check(core)
            try checkWorkAllowed()
        }
        try check()
        let (state, adapter) = try await Self.rekordboxCueWork.run {
            Result {
                try check()
                guard let state = try store.load(kind: .rekordbox, libraryID: libraryID) else {
                    throw RekordboxCueReviewError.savedStateUnavailable
                }
                return (state, try ExternalLibraryLocalCueSync(state: state))
            }
        }.get()
        try check()
        let librarySource = libraryReadSource()
        let performanceSource = BackgroundOwnedValue(performance)
        let external = try await reader.readSaved(
            state: state, library: librarySource.withValue { $0 }, completeHotCueExport: completeHotCueExport,
            completeMemoryMarkExport: completeMemoryMarkExport, checkWorkAllowed: check)

        let proposal = try await Self.rekordboxCueWork.run {
            librarySource.withValue { library in
                performanceSource.withValue { performance in
                    Result {
                        try adapter.compare(
                            with: external, library: library, performance: performance,
                            includeHotCues: completeHotCueExport,
                            includeMemoryMarks: completeMemoryMarkExport, checkWorkAllowed: check)
                    }
                }
            }
        }.get()
        try check()
        return .init(
            proposal: proposal, store: store, state: state, adapter: adapter,
            completeHotCueExport: completeHotCueExport, completeMemoryMarkExport: completeMemoryMarkExport)
    }

    /// Apply the reviewed local changes after checking the saved state and sources again.
    func applyReviewedRekordboxCues(
        _ review: RekordboxCueReview, using reader: RekordboxProviderReader = .init(),
        acceptingConflict index: Int? = nil,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws {
        guard index != nil || review.proposal.conflicts.isEmpty else {
            throw RekordboxCueReviewError.unresolvedConflicts
        }
        guard review.completeHotCueExport || review.completeMemoryMarkExport else { return }
        let current = try await reviewSavedRekordboxCues(
            libraryID: review.state.libraryID, in: review.store, using: reader,
            completeHotCueExport: review.completeHotCueExport,
            completeMemoryMarkExport: review.completeMemoryMarkExport,
            checkWorkAllowed: checkWorkAllowed)
        let proposal = try await Self.rekordboxCueWork.run {
            Result {
                guard current.state == review.state, current.proposal == review.proposal else {
                    throw RekordboxCueReviewError.staleReview
                }
                guard let index else { return current.proposal }
                guard let resolved = current.proposal.acceptingExternalConflict(at: index) else {
                    throw RekordboxCueReviewError.conflictValueUnavailable
                }
                return resolved
            }
        }.get()
        try await applyReviewedLocalCueEdits(
            proposal, using: current.adapter, checkWorkAllowed: checkWorkAllowed)
        await performancePersistence.flush()
        try await saveConfirmedCueCheckpoint(
            current, applied: proposal, using: reader, checkWorkAllowed: checkWorkAllowed)
    }

    private func saveConfirmedCueCheckpoint(
        _ review: RekordboxCueReview, applied proposal: ExternalLibrarySyncProposal,
        using reader: RekordboxProviderReader,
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
        let external = try await reader.readSaved(
            state: review.state, library: librarySource.withValue { $0 },
            completeHotCueExport: review.completeHotCueExport,
            completeMemoryMarkExport: review.completeMemoryMarkExport, checkWorkAllowed: check)
        try check()
        guard external.sourceRevision == proposal.externalRevision, generation == localCueInputGeneration else {
            throw RekordboxCueReviewError.staleReview
        }

        let url = store.root.appendingPathComponent("performance.json")
        let outcome: Result<Void, any Error> = await withTaskCancellationHandler {
            await Self.rekordboxCueWork.run {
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
                            includeHotCues: review.completeHotCueExport,
                            includeMemoryMarks: review.completeMemoryMarkExport,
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
            throw RekordboxCueReviewError.staleReview
        }
    }
}
