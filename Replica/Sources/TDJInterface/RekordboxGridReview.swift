import Foundation
import TDJCore
import os

enum RekordboxGridReviewError: LocalizedError, Equatable {
    case savedStateUnavailable, staleReview, unresolvedConflicts

    var errorDescription: String? {
        switch self {
        case .savedStateUnavailable: "Select a saved rekordbox library."
        case .staleReview: "The grid review is out of date. Compare the libraries again."
        case .unresolvedConflicts: "Resolve the grid conflicts before applying the review."
        }
    }
}

struct RekordboxGridReview: Sendable {
    let proposal: ExternalLibrarySyncProposal
    var trackLinks: [ExternalLibraryTrackLink] { state.trackLinks }
    fileprivate let store: ExternalLibrarySyncStore
    fileprivate let state: ExternalLibrarySyncState
    fileprivate let adapter: ExternalLibraryLocalGridSync
}

extension ReplicaModel {
    private static let rekordboxGridWork = BackgroundFileWork(label: "org.generikdj.rekordbox-grid-review")

    func reviewSavedRekordboxGrids(
        libraryID: String, in store: ExternalLibrarySyncStore, using reader: RekordboxProviderReader = .init(),
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws -> RekordboxGridReview {
        try checkGridSyncIdle()
        let core = playback.core
        let check: ExternalLibrarySyncCheck = {
            try WaveformWork.check(core)
            try checkWorkAllowed()
        }
        let (state, adapter) = try await Self.rekordboxGridWork.run {
            Result {
                try check()
                guard let state = try store.load(kind: .rekordbox, libraryID: libraryID) else {
                    throw RekordboxGridReviewError.savedStateUnavailable
                }
                return (state, try ExternalLibraryLocalGridSync(state: state))
            }
        }.get()
        let workspace = try await service
        let library = BackgroundOwnedValue(await workspace.snapshot())
        try checkGridSyncIdle()
        let external = try await reader.readSaved(
            state: state, library: library.withValue { $0 }, checkWorkAllowed: check)
        let proposal = try await Self.rekordboxGridWork.run {
            library.withValue { library in
                Result { try adapter.compare(with: external, library: library, checkWorkAllowed: check) }
            }
        }.get()
        try checkGridSyncIdle()
        try check()
        return .init(proposal: proposal, store: store, state: state, adapter: adapter)
    }

    func applyReviewedRekordboxGrids(
        _ review: RekordboxGridReview, using reader: RekordboxProviderReader = .init(),
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck = {}
    ) async throws {
        guard review.proposal.conflicts.isEmpty else { throw RekordboxGridReviewError.unresolvedConflicts }
        let current = try await reviewSavedRekordboxGrids(
            libraryID: review.state.libraryID, in: review.store, using: reader, checkWorkAllowed: checkWorkAllowed)
        let matches = await Self.rekordboxGridWork.run {
            current.state == review.state && current.proposal == review.proposal
        }
        guard matches else { throw RekordboxGridReviewError.staleReview }
        let workspace = try await service
        try checkGridSyncIdle()
        let protected = gridSyncDeckProtection()
        let core = playback.core
        let check: ExternalLibrarySyncCheck = {
            try WaveformWork.check(core)
            try checkWorkAllowed()
            try protected.check()
        }
        let changed = try await workspace.applyReviewedExternalGrids(
            current.proposal, using: current.adapter, protectedTracks: protected.trackIDs, checkWorkAllowed: check)
        adoptLibrary(changed)
        try await confirmRekordboxGrids(current, using: reader, checkWorkAllowed: check)
    }

    private func checkGridSyncIdle() throws {
        try WaveformWork.check(playback.core)
        guard preparingTrack.isEmpty, !recordingStarting, !recordingFinishing, !playback.isRecording else {
            throw WaveformWorkPaused()
        }
    }

    private func confirmRekordboxGrids(
        _ review: RekordboxGridReview, using reader: RekordboxProviderReader,
        checkWorkAllowed: @escaping ExternalLibrarySyncCheck
    ) async throws {
        try checkGridSyncIdle()
        let workspace = store
        let library = try await Self.rekordboxGridWork.run {
            Result {
                try checkWorkAllowed()
                return BackgroundOwnedValue(try workspace.load(includeWaveforms: false))
            }
        }.get()
        let external = try await reader.readSaved(
            state: review.state, library: library.withValue { $0 }, checkWorkAllowed: checkWorkAllowed)
        try checkGridSyncIdle()
        guard external.sourceRevision == review.proposal.externalRevision else {
            throw RekordboxGridReviewError.staleReview
        }

        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let verify: ExternalLibrarySyncCheck = {
            if cancelled.withLock({ $0 }) { throw CancellationError() }
            try checkWorkAllowed()
        }
        let outcome: Result<Void, any Error> = await withTaskCancellationHandler {
            await Self.rekordboxGridWork.run {
                library.withValue { library in
                    Result {
                        try verify()
                        let checkpoint = try review.adapter.confirmedCheckpoint(
                            for: review.proposal, external: external, savedLibrary: library, checkWorkAllowed: verify)
                        guard checkpoint != review.state else { return }
                        try review.store.save(checkpoint, replacing: review.state, checkWorkAllowed: verify)
                    }
                }
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
        do { try outcome.get() } catch ExternalLibrarySyncStoreError.staleState {
            throw RekordboxGridReviewError.staleReview
        }
    }
}
